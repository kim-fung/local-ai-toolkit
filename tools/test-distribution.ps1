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
    if ($code -ne $expected -or $report.publication -cne 'blocked' -or
        $report.privateTests -cne 'not-assessed' -or $report.releaseApproval -cne 'required') {
        throw "Unexpected distribution result: exit $code; $($report.problem)"
    }
    $report
}

$real = Read-Report 2 @()
if ($real.status -cne 'pending-human-review' -or $real.routes.Count -ne 10 -or $real.inventory.sdk.files.Count -ne 3) {
    throw 'Incomplete distribution report.'
}
foreach ($row in $real.routes) {
    if ($row.publication -cne 'blocked' -or 'explicit-release-approval' -cnotin $row.blockers -or $row.blockers.Count -lt 2) {
        throw "Missing hold: $($row.route)"
    }
    foreach ($id in $row.blockers -cne 'explicit-release-approval') {
        if (!$real.inventory[$id].action -or !$real.inventory[$id].files.Count) { throw "Missing action: $id" }
    }
    if (('sdk' -cin $row.blockers) -ne ($row.route -cin 'windows-local-ai','plugin','catalog','source') -or
        ('guide' -cin $row.blockers) -ne ($row.route -cin 'offline-guide','source')) { throw 'Wrong route scope.' }
}
$text = pwsh -NoProfile -NonInteractive -File $check
if ($LASTEXITCODE -ne 2 -or !($text -match 'Publication blocked') -or !($text -match 'starter-winui: blocked')) { throw 'Missing human report.' }

$options = @('-FixtureRoot',$fixture)
try {
    foreach ($file in ($real.inventory.Values.files | Sort-Object -Unique)) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$fixture/$file"))
        [IO.File]::Copy("$repo/$file", "$fixture/$file")
    }
    $null = Read-Report 2 $options
    foreach ($file in 'docs/dependency-notices.md','models/catalog/catalog.json','site/explorer.png',
        'templates/dotnet/Program.cs','templates/inputs.json','plugins/windows-local-ai/skills/windows-local-ai/references/windows-ml.md',
        'plugins/windows-local-ai/skills/windows-local-ai-verify/NOTICE.md') {
        [IO.File]::AppendAllText("$fixture/$file", "`n")
        $bad = Read-Report 1 $options
        if ($bad.status -cne 'invalid' -or !$bad.problem -or $bad.routes.Count) { throw "Missed drift: $file" }
        [IO.File]::Copy("$repo/$file", "$fixture/$file", $true)
    }
    [IO.File]::Delete("$fixture/site/office-guide.png")
    $null = Read-Report 1 $options
    'PASS: ten publication holds, human and JSON reports, seven changed inputs and one missing screenshot.'
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
