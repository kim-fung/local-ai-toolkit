#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/build.ps1"
node "$PSScriptRoot/test.cjs"
if ($LASTEXITCODE) { throw 'Offline tests failed.' }
$savedModel, $savedApp = $env:WINAI_MODEL, $env:WINAI_ELECTRON
try {
    $env:WINAI_MODEL = ''
    $env:WINAI_ELECTRON = ''
    $output = & "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -RunLocal
    if ([IO.File]::ReadAllText("$PSScriptRoot/capability.txt").Trim() -eq 'search') {
        if ($LASTEXITCODE -ne 2 -or !($output -match 'Local inference unavailable for search')) { throw 'Expected explicit search refusal.' }
    } elseif ($LASTEXITCODE -or !($output -match 'Local model unavailable')) { throw 'Expected explicit local fallback.' }
} finally {
    $env:WINAI_MODEL, $env:WINAI_ELECTRON = $savedModel, $savedApp
}
# The deliberately refused request above is a successful test.
exit 0
