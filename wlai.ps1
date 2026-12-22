#Requires -Version 7.0
# Compatibility for early preview scripts. Keep argument tokens intact.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/lait.ps1" @args
exit $LASTEXITCODE
