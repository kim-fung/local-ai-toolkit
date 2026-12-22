#Requires -Version 7.0
param([switch]$Smoke, [switch]$RunLocal)
$ErrorActionPreference = 'Stop'
if ($Smoke) { & "$PSScriptRoot/test.ps1"; return }
$electron = $env:WINAI_ELECTRON
$options = @()
if ($RunLocal) { $options += '--local' }
if ($electron -match '^[a-z]:[\\/].*[\\/]electron\.exe$' -and [IO.File]::Exists($electron)) {
    & $electron "$PSScriptRoot/main.cjs" @options
} else {
    'Electron not configured or missing. Running the Node console sample instead (no window).'
    node "$PSScriptRoot/desk.cjs" @options
}
if ($LASTEXITCODE) { throw 'Starter failed.' }
