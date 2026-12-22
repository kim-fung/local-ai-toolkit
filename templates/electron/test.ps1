#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/build.ps1"
node "$PSScriptRoot/test.cjs"
if ($LASTEXITCODE) { throw 'Offline tests failed.' }
$savedModel, $savedApp = $env:WINAI_MODEL, $env:WINAI_ELECTRON
try {
    $env:WINAI_MODEL = ''
    $env:WINAI_ELECTRON = ''
    $output = & "$PSScriptRoot/run.ps1" -RunLocal
    if (!($output -match 'Local model unavailable')) { throw 'Expected explicit local fallback.' }
} finally {
    $env:WINAI_MODEL, $env:WINAI_ELECTRON = $savedModel, $savedApp
}
