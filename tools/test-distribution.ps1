#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$check = "$PSScriptRoot/check-distribution.ps1"
$repo = Split-Path $PSScriptRoot
$fixture = Join-Path ([IO.Path]::GetTempPath()) "distribution test $([guid]::NewGuid())"

function Read-Report($expected, $options) {
    $output = pwsh -NoProfile -NonInteractive -File $check -Json @options
    $code = $LASTEXITCODE
    $report = $output | ConvertFrom-Json -AsHashtable
    $t = $report.transition
    if ($t.reporting -cne 'github-only' -or $t.liveChecksPerformed -isnot [bool] -or $t.liveChecksPerformed -or
        $t.visibility -cne 'public' -or $t.community -cne 'open' -or
        $t.beforeVisibility -isnot [array] -or $t.beforeVisibility.Count -ne 0 -or
        $t.beforeRelease -isnot [array] -or $t.beforeRelease.Count -ne 2 -or
        ($t.beforeRelease -join ',') -cne 'review-reporting-status,exact-artifact-approval') {
        throw 'Missing or unsafe visibility or release sequence.'
    }
    if ($report.projectHolds.confidentialReporting -notmatch 'SECURITY\.md' -or
        $report.projectHolds.acceptance -notmatch 'human acceptance') { throw 'Missing project-wide publication holds.' }
    if ($code -ne $expected -or $report.publication -cne 'blocked' -or
        $report.privateTests -cne 'not-assessed' -or $report.releaseApproval -cne 'required') {
        throw "Unexpected distribution result: exit $code; $($report.problem)"
    }
    $report
}

$real = Read-Report 2 @()
if ($real.status -cne 'pending-human-review' -or $real.routes.Count -ne 12 -or $real.inventory.sdk.files.Count -ne 3) {
    throw 'Incomplete distribution report.'
}
$plugin = @('local-ai-toolkit','local-ai-toolkit-verify','local-ai-toolkit-migrate','sdk','plugin')
$scope = @{
    'local-ai-toolkit'=@('local-ai-toolkit','sdk')
    'local-ai-toolkit-verify'=@('local-ai-toolkit-verify')
    'local-ai-toolkit-migrate'=@('local-ai-toolkit-migrate')
    plugin=$plugin
    catalog=$plugin + 'catalog'
    'offline-guide'=@('guide')
    'starter-dotnet'=@('starters','dotnet')
    'starter-electron'=@('starters','electron')
    'starter-foundry'=@('starters','foundry')
    'starter-server'=@('starters','server')
    'starter-winui'=@('starters','winui')
    source=$plugin + @('catalog','models','guide','starters','dotnet','electron','foundry','server','winui','source')
}
foreach ($name in $scope.Keys) {
    $rows = @($real.routes | Where-Object { $_.route -ceq $name })
    $row = $rows[0]
    $holds = $scope[$name] + 'explicit-release-approval'
    if ($rows.Count -ne 1 -or $row.publication -cne 'blocked' -or
        (Compare-Object $holds $row.blockers -CaseSensitive)) {
        throw "Wrong route scope: $name"
    }
    foreach ($id in $row.blockers -cne 'explicit-release-approval') {
        if (!$real.inventory[$id].action -or !$real.inventory[$id].files.Count) { throw "Missing action: $id" }
    }
}
$source = $real.inventory.source.files
$sdk = Get-Content -Raw -LiteralPath "$repo/src/inputs.json" | ConvertFrom-Json -AsHashtable
foreach ($file in $sdk.shared + $sdk.dotnet + $sdk.javascript) {
    if ($file -cnotin $source) { throw "Missing SDK input: $file" }
}
if (($source -cmatch '^examples/.+\.lock\.json$').Count -ne 12 -or
    ($source -cmatch '^src/(FeatureAdapters|FoundryAdapter|MediaAdapters|SearchAdapter)/[^/]+\.(cs|mjs)$').Count -ne 21 -or
    ($source | Group-Object -CaseSensitive | Where-Object Count -gt 1)) { throw 'Wrong source coverage.' }
$text = pwsh -NoProfile -NonInteractive -File $check
if ($LASTEXITCODE -ne 2 -or !($text -match 'Publication blocked') -or !($text -match 'starter-winui: blocked') -or
    !($text -match 'Public source and community contributions are open') -or !($text -match 'GitHub private vulnerability reporting.*testing is deferred.*before release') -or
    !($text -match 'All routes: .*SECURITY\.md') -or !($text -match 'All routes: .*human acceptance')) { throw 'Missing human report.' }

$options = @('-FixtureRoot',$fixture)
try {
    foreach ($file in ($real.inventory.Values.files | Sort-Object -Unique)) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$fixture/$file"))
        [IO.File]::Copy("$repo/$file", "$fixture/$file")
    }
    $null = Read-Report 2 $options
    $changes = @(
        'THIRD-PARTY-NOTICES.md','docs/transformers-license.txt',
        'docs/dependency-notices.md','docs/package-licenses.md','docs/gpt2-license.txt','models/catalog/catalog.json','site/explorer.png',
        'docs/branding/social-preview.png','docs/branding/social-preview.svg',
        'templates/dotnet/Program.cs','templates/electron/main.cjs','templates/foundry/Program.cs','templates/server/Program.cs','src/FoundryAdapter/LocalFoundry.cs','templates/winui/packages.lock.json',
        'templates/inputs.json','tools/project-entry.ps1','tools/test-vision-fixture.ps1','examples/local-caption/Caption.cs',
        'plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ml.md',
        'plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/references/verification.md',
        'plugins/local-ai-toolkit/skills/local-ai-toolkit-migrate/references/transitions.md',
        'plugins/local-ai-toolkit/plugin.json','.github/plugin/marketplace.json',
        'SECURITY.md','examples/ort-runtime.ps1','examples/foundry-local-notes/managed.lock.json',
        'examples/foundry-local-notes/packages.lock.json','examples/desktop-ocr/packages.lock.json',
        'src/inputs.json','src/LocalPipeline/Pipeline.cs','src/javascript/captions.mjs',
        'src/SearchAdapter/LocalSearch.cs','src/FeatureAdapters/local-chat.mjs','src/MediaAdapters/LocalCaption.cs'
    )
    foreach ($file in $changes) {
        [IO.File]::AppendAllText("$fixture/$file", "`n")
        $bad = Read-Report 1 $options
        if ($bad.status -cne 'invalid' -or !$bad.problem -or $bad.routes.Count) { throw "Missed drift: $file" }
        foreach ($id in $real.inventory.Keys) {
            if ($file -cin $real.inventory[$id].files -and
                (!$bad.inventory[$id].sha256 -or $bad.inventory[$id].sha256 -ceq $real.inventory[$id].sha256)) {
                throw "Mutation did not change $id for $file"
            }
        }
        [IO.File]::Copy("$repo/$file", "$fixture/$file", $true)
    }
    # Nested legal mismatches stop collection validation before any hashes are reported.
    $notice = 'plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/NOTICE.md'
    [IO.File]::AppendAllText("$fixture/$notice", "`n")
    $null = Read-Report 1 $options
    [IO.File]::Copy("$repo/$notice", "$fixture/$notice", $true)
    [IO.File]::Delete("$fixture/docs/guide/office-guide.png")
    $null = Read-Report 1 $options
    "PASS: twelve publication holds, human and JSON reports, $($changes.Count) digest mutations, one notice mismatch and one missing screenshot."
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
