#Requires -Version 7.0
# Spelled-out checkout command. Resolve only the adjacent trusted launcher.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/lait.ps1" @args
exit $LASTEXITCODE
