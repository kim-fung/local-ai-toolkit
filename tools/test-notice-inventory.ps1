#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$script = 'tools/notice-inventory.ps1'
$feed = 'examples/winui-local-ai/feed.csv'
$lock = 'examples/winui-local-ai/packages.lock.json'
$managed = 'examples/foundry-local-notes/managed.lock.json'
$native = 'examples/foundry-local-notes/packages.lock.json'
$json = & "$repo/$script" -Json
$text = (& "$repo/$script") -join "`n"
$report = $json | ConvertFrom-Json -AsHashtable
$c = $report.counts
if ($report.publication -cne 'blocked' -or $report.reportingDecision -cne 'github-only' -or $report.reportingVerification -cne 'pending' -or
    $c.locks -ne 12 -or $c.direct -ne 16 -or $c.transitive -ne 116 -or $c.packageVersions -ne 33 -or
    $c.feedOnly -ne 1 -or $c.missing -ne 25 -or $c.pointerOnly -ne 8 -or
    $report.targets.Count -ne 22 -or @($report.targets | Where-Object { $_.count -eq 0 }).Count -ne 3 -or
    $text -cnotmatch 'Publication blocked' -or $text -cnotmatch 'Feed only' -or $text -cnotmatch 'Direct examples/' -or
    $text -cnotmatch 'Transitive examples/' -or $text -cnotmatch 'license evidence: missing') { throw 'Incomplete report' }

$index = @{}
foreach ($row in $report.packages) {
    $index.Add("$($row.id)@$($row.version)", $row)
    if ($row.noticeReview -cne 'required') { throw 'Missing notice hold' }
}

# Compare the review register with the exact offline package identities. No network.
$remaining = $index.Clone()
foreach ($line in Get-Content -LiteralPath "$repo/docs/package-licenses.md") {
    if (!$line.StartsWith('| [')) { continue }
    if ($line -cnotmatch '^\| \[([A-Za-z0-9.-]+)\]\(https://www\.nuget\.org/packages/\1/([0-9.]+)\) \| \2 \| (MIT expression|MIT file|WebView2 file|Windows SDK link|Windows SDK file|Windows App SDK file) \|$') {
        throw 'Review license register format, name, evidence and version link.'
    }
    $key = "$($Matches[1])@$($Matches[2])"
    $label = $Matches[3]
    if (!$remaining.ContainsKey($key)) { throw "Unexpected or repeated license entry: $key" }
    # Categories from the reviewed listings. Never infer a new version's terms.
    $category = switch -Regex ($key) {
        '^Microsoft\.Web\.WebView2@1\.0\.3719\.77$' { 'WebView2 file'; break }
        '^Microsoft\.Windows\.SDK\.BuildTools\.MSIX@1\.7\.251221100$' { 'Windows SDK file'; break }
        '^Microsoft\.Windows\.SDK\.(BuildTools@10\.0\.28000\.3231|NET\.Ref@10\.0\.26100\.87)$' { 'Windows SDK link'; break }
        '^Microsoft\.WindowsAppSDK\.(Base|Foundation|InteractiveExperiences|WinUI)@2\.7\.0$' { 'Windows App SDK file'; break }
        '^Microsoft\.(AI\.Foundry\.Local(\.Runtime)?@2\.5\.0|ML\.OnnxRuntime(\.Managed)?@1\.32\.0|ML\.OnnxRuntimeGenAI\.(Foundry|Managed)@0\.20\.0)$' { 'MIT file'; break }
        '^(Betalgo\.Ranul\.OpenAI@9\.1\.0|System\.Numerics\.Tensors@9\.0\.0|Microsoft\.Bcl\.AsyncInterfaces@9\.0\.0)$' { 'MIT expression'; break }
        '^Microsoft\.Extensions\.(AI\.Abstractions@9\.[58]\.0|(Configuration(\.Binder)?|Diagnostics|Http|Options\.ConfigurationExtensions)@9\.0\.0|(DependencyInjection|Logging)@9\.0\.9)$' { 'MIT expression'; break }
        '^(Microsoft\.Extensions\.((Configuration|Diagnostics)\.Abstractions@9\.0\.0|((DependencyInjection|Logging)\.Abstractions|Options|Primitives)@9\.0\.9)|System\.ComponentModel\.Annotations@5\.0\.0)$' { 'MIT expression'; break }
        default { throw "Review new package license: $key" }
    }
    if ($label -cne $category) { throw "Review changed license evidence: $key" }
    $remaining.Remove($key)
}
if ($remaining.Count) { throw 'License register omits a locked or feed package version.' }
$old = $index['Microsoft.Extensions.AI.Abstractions@9.5.0']
$new = $index['Microsoft.Extensions.AI.Abstractions@9.8.0']
$web = $index['Microsoft.Web.WebView2@1.0.3719.77']
$ref = $index['Microsoft.Windows.SDK.NET.Ref@10.0.26100.87']
if ($old.uses.Count -ne 1 -or $old.uses[0].source -cne $managed -or $new.uses[0].source -cne $native -or
    $new.licenseEvidence -cne 'missing' -or $ref.uses.Count -ne 0 -or $ref.feedEvidence.source -cne $feed -or
    $web.uses.Count -ne 12 -or $web.feedEvidence.terms -cne 'LICENSE.txt' -or
    @($web.uses | Where-Object { $_.project -ceq 'winui-local-ai' -and $_.type -ceq 'Transitive' }).Count -ne 2) {
    throw 'Incorrect scope, version or feed join'
}

$fixture = Join-Path ([IO.Path]::GetTempPath()) "notice test $([guid]::NewGuid())"
function Test-Rejection($source, $replacement, $expected) {
    $path = Join-Path $fixture $source
    if ($null -eq $replacement) { Remove-Item -LiteralPath $path }
    else { Set-Content -LiteralPath $path -Value $replacement -NoNewline }
    $failure = $null
    try { & "$fixture/$script" -Json | Out-Null }
    catch { $failure = $_.Exception.Message }
    finally { Copy-Item -LiteralPath "$repo/$source" -Destination $path -Force }
    if (!$failure -or $failure -notmatch $expected) { throw "Wrong rejection for $source`: $failure" }
}

try {
    $sources = $report.targets | ForEach-Object { $_.source } | Sort-Object -Unique
    foreach ($source in (@($script,'tools/collection.ps1',$feed) + $sources)) {
        $path = Join-Path $fixture $source
        New-Item -ItemType Directory -Path (Split-Path $path) -Force | Out-Null
        Copy-Item -LiteralPath "$repo/$source" -Destination $path
    }
    if ((& "$fixture/$script" -Json) -cne $json -or ((& "$fixture/$script") -join "`n") -cne $text) {
        throw 'Output changed in a relocated fixture'
    }
    $raw = Get-Content -LiteralPath "$repo/$lock" -Raw
    $csv = Get-Content -LiteralPath "$repo/$feed" -Raw
    Test-Rejection $managed $null 'managed.lock.json'
    Test-Rejection $lock '{' '.'
    Test-Rejection $lock ($raw.Replace('"type": "Transitive"','"type": "Transitive", "requested": "[2.7.0, )"')) 'Unexpected fields'
    $sample = $raw | ConvertFrom-Json -AsHashtable
    $winui = $sample.dependencies['net11.0-windows10.0.26100']['Microsoft.WindowsAppSDK.WinUI']
    $requested = $winui.requested
    $winui.Remove('requested')
    Test-Rejection $lock ($sample | ConvertTo-Json -Depth 8) 'Invalid direct request'
    $winui.requested = 'latest'
    Test-Rejection $lock ($sample | ConvertTo-Json -Depth 8) 'Invalid direct request'
    $winui.requested = $requested
    $winui.dependencies = @('Microsoft.Web.WebView2')
    Test-Rejection $lock ($sample | ConvertTo-Json -Depth 8) 'Invalid dependencies'
    $winui.dependencies = @{ 'Microsoft.Web.WebView2' = $null }
    Test-Rejection $lock ($sample | ConvertTo-Json -Depth 8) 'Invalid dependency edge'
    $winui.dependencies = @{ 'Microsoft.Web.WebView2' = '[broken]' }
    Test-Rejection $lock ($sample | ConvertTo-Json -Depth 8) 'Invalid dependency edge'
    Test-Rejection $lock ($raw.Replace('"resolved": "2.7.0"','"resolved": "[2.7.0, )"')) 'Invalid package record'
    Test-Rejection $lock ($raw.Replace('"type": "Direct"','"type": "Direct", "type": "Transitive"')) 'Duplicate JSON property'
    Test-Rejection $lock ($raw.Replace('Microsoft.WindowsAppSDK.WinUI','microsoft.windows.sdk.buildtools')) 'Duplicate package'
    Test-Rejection $feed $null 'feed.csv'
    Test-Rejection $feed ($csv.Replace('LICENSE.txt','')) 'Unreviewed feed change'
    Test-Rejection $feed ($csv.TrimEnd() + "`n" + ($csv -split "`n")[1]) 'Unreviewed feed change'

    # A valid different version must not inherit a pointer from another project.
    Set-Content -LiteralPath "$fixture/$lock" -Value ($raw.Replace('1.0.3719.77','1.0.3719.78'))
    $changed = & "$fixture/$script" -Json | ConvertFrom-Json
    $extra = @($changed.packages | Where-Object version -eq '1.0.3719.78')
    if ($extra.Count -ne 1 -or $extra[0].uses.Count -ne 2 -or $extra[0].feedEvidence -or
        $extra[0].licenseEvidence -cne 'missing' -or $changed.counts.packageVersions -ne 34) { throw 'Version evidence leaked' }
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
'Notice inventory: deterministic text and JSON, 12 locks, 33 package versions, 15 mutations passed.'
