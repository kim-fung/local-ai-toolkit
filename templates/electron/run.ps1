#Requires -Version 7.0
param([switch]$Smoke, [switch]$RunLocal)
$ErrorActionPreference = 'Stop'
if ($Smoke) { & "$PSScriptRoot/test.ps1"; return }
if ($RunLocal -and [IO.File]::ReadAllText("$PSScriptRoot/capability.txt").Trim() -eq 'search') {
    'Local inference unavailable for search. Run ./run.ps1 without -RunLocal.'
    exit 2
}
$electron = $env:WINAI_ELECTRON
$options = @()
if ($RunLocal) { $options += '--local' }
if ($electron -match '^[a-z]:[\\/].*[\\/]electron\.exe$' -and [IO.File]::Exists($electron)) {
    $arguments = @('"{0}/main.cjs"' -f $PSScriptRoot) + $options
    $process = Start-Process -FilePath $electron -ArgumentList $arguments -Wait -PassThru
    exit $process.ExitCode
} else {
    'Electron not configured or missing. Running the Node console sample instead (no window).'
    node "$PSScriptRoot/desk.cjs" @options
}
if ($LASTEXITCODE) { throw 'Starter failed.' }
