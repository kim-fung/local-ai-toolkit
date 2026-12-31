#Requires -Version 7.4
param([switch]$Json)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$root = Split-Path $PSScriptRoot
$feed = 'examples/winui-local-ai/feed.csv'
# Expected target sizes in the selected snapshot, including intentionally empty graphs.
$desktop = @{ 'net11.0' = 0 }
$windows = @{ 'net11.0-windows10.0.26100' = 7; 'net11.0-windows10.0.26100/win-x64' = 2 }
$locks = [ordered]@{
    'examples/desktop-ocr/packages.lock.json' = $desktop
    'examples/dotnet-local-pipeline/packages.lock.json' = $desktop
    'examples/foundry-local-notes/managed.lock.json' = @{ 'net11.0' = 11; 'net11.0/win-x64' = 0 }
    'examples/foundry-local-notes/packages.lock.json' = @{ 'net11.0' = 17; 'net11.0/win-x64' = 3 }
    'examples/image-studio/packages.lock.json' = $windows
    'examples/knowledge-assistant/packages.lock.json' = $windows
    'examples/local-ai-explorer/packages.lock.json' = $windows
    'examples/local-ai-explorer/Workers/Foundry/packages.lock.json' = @{ 'net11.0' = 17; 'net11.0/win-x64' = 3 }
    'examples/local-ai-explorer/packages.net10.lock.json' = @{ 'net10.0-windows10.0.26100' = 7; 'net10.0-windows10.0.26100/win-x64' = 2 }
    'examples/local-ai-explorer/Workers/Foundry/packages.net10.lock.json' = @{ 'net10.0' = 24; 'net10.0/win-x64' = 3 }
    'examples/meeting-assistant/packages.lock.json' = $windows
    'examples/winui-local-ai/packages.lock.json' = $windows
}

function Assert-LocalInput($source) {
    $path = $root
    foreach ($part in $source.Split('/')) {
        $path = Join-Path $path $part
        if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Linked input: $source"
        }
    }
}

$packages = [ordered]@{}
function Get-PackageRow($id, $version) {
    $key = "$id@$version".ToLowerInvariant()
    if (!$packages.Contains($key)) {
        $packages[$key] = [ordered]@{
            id=$id; version=$version; uses=@(); feedEvidence=$null
            licenseEvidence='missing'; noticeReview='required'
        }
    }
    $packages[$key]
}

$idPattern = '\A[A-Za-z0-9]+(?:[._-][A-Za-z0-9]+)*\z'
$number = '[0-9]+(?:\.[0-9]+){2,3}'
$requestPattern = "\A\[($number), (?:\)|\1\])\z"
$edgePattern = "\A(?:$number|\[$number, $number\))\z"
$direct = $transitive = 0
$targets = foreach ($source in $locks.Keys) {
    Assert-LocalInput $source
    $lock = Read-Manifest $root $source
    Assert-Keys $lock @('version','dependencies') $source
    if ($lock.version -isnot [long] -or $lock.version -ne 1) { throw "Unexpected lock version: $source" }
    Assert-Keys $lock.dependencies @($locks[$source].Keys) $source
    foreach ($target in $lock.dependencies.Keys) {
        $graph = $lock.dependencies[$target]
        if ($graph -isnot [Collections.IDictionary] -or $graph.psbase.Count -ne $locks[$source][$target]) {
            throw "Unexpected package count: $source $target"
        }
        $seen = @{}
        foreach ($id in $graph.psbase.Keys) {
            $entry = $graph[$id]
            if ($seen.ContainsKey($id)) { throw "Duplicate package: $source $target" }
            $seen[$id] = $true
            if ($id -cnotmatch $idPattern -or
                $entry -isnot [Collections.IDictionary] -or $entry.type -isnot [string] -or
                $entry.type -cnotin 'Direct','Transitive' -or $entry.resolved -isnot [string] -or
                $entry.resolved -cnotmatch "\A$number\z" -or
                $entry.contentHash -isnot [string] -or $entry.contentHash -cnotmatch '\A[A-Za-z0-9+/]{86}==\z') {
                throw "Invalid package record: $source $target"
            }
            $fields = @('type','resolved','contentHash')
            if ($entry.type -ceq 'Direct') {
                $fields += 'requested'
                if ($entry.requested -isnot [string] -or $entry.requested -cnotmatch $requestPattern) {
                    throw "Invalid direct request: $source $target $id"
                }
            }
            if ($entry.Contains('dependencies')) {
                $fields += 'dependencies'
                $edges = $entry.dependencies
                if ($edges -isnot [Collections.IDictionary]) { throw "Invalid dependencies: $source $target $id" }
                $edgeIds = @{}
                foreach ($name in $edges.psbase.Keys) {
                    if ($name -cnotmatch $idPattern -or $edgeIds.ContainsKey($name) -or
                        $edges[$name] -isnot [string] -or $edges[$name] -cnotmatch $edgePattern) {
                        throw "Invalid dependency edge: $source $target $id"
                    }
                    $edgeIds[$name] = $true
                }
            }
            Assert-Keys $entry $fields "$source $target $id"
            $row = Get-PackageRow $id $entry.resolved
            $row.uses += [ordered]@{ project=$source.Split('/')[1]; source=$source; target=$target; type=$entry.type }
            if ($entry.type -ceq 'Direct') { $direct++ } else { $transitive++ }
        }
        [ordered]@{ source=$source; target=$target; count=$seen.Count }
    }
}

# Pin the reviewed input, not a URL or an archive to open. Normalize line endings only.
Assert-LocalInput $feed
$lines = Get-Content -LiteralPath (Join-Path $root $feed)
$digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines -join "`n")))
if ($digest -cne '4762C26A9CED3BA639AB128C5B80FFFCDDA37EE2C2C426F4EDEAD94A7CF3C757') {
    throw "Unreviewed feed change: $feed"
}
foreach ($record in ($lines | ConvertFrom-Csv)) {
    if ($record.archive -cnotmatch '\A([a-z.0-9]+?)\.([0-9]+(?:\.[0-9]+){2,3})\.nupkg\z') { throw 'Invalid feed archive' }
    $row = Get-PackageRow $Matches[1] $Matches[2]
    if ($row.feedEvidence) { throw 'Duplicate feed archive' }
    $row.feedEvidence = [ordered]@{ source=$feed; archive=$record.archive; sha256=$record.sha256; terms=$record.terms }
    $row.licenseEvidence = 'pointer-only'
}

$rows = @($packages.Values)
$report = [ordered]@{
    publication='blocked'; review='docs/dependency-notices.md'; reportingDecision='github-only'; reportingVerification='pending'; reportingSource='SECURITY.md'
    counts=[ordered]@{
        locks=$locks.Count; direct=$direct; transitive=$transitive; packageVersions=$rows.Count
        feedOnly=@($rows | Where-Object { !$_.uses.Count }).Count
        missing=@($rows | Where-Object { !$_.feedEvidence }).Count
        pointerOnly=@($rows | Where-Object { $_.feedEvidence }).Count
    }
    targets=$targets; packages=$rows
}
if ($Json) { $report | ConvertTo-Json -Depth 8; return }
'Publication blocked. See docs/dependency-notices.md. GitHub private reporting verification pending (SECURITY.md).'
'All license texts and notices require review. Feed pointers are not permission.'
($report.counts.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' '
foreach ($scope in $targets) { "$($scope.source) $($scope.target): $($scope.count)" }
foreach ($row in $rows) {
    "$($row.id) $($row.version) | license evidence: $($row.licenseEvidence)"
    foreach ($use in $row.uses) { "  $($use.type) $($use.source) $($use.target)" }
    if (!$row.uses.Count) { '  Feed only (not locked)' }
    if ($row.feedEvidence) { "  $feed $($row.feedEvidence.archive) terms: $($row.feedEvidence.terms)" }
}
