#Requires -Version 7.0
# Compatibility for scripts written before the winai rename. Keep argument tokens intact.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/winai.ps1" @args
exit $LASTEXITCODE
