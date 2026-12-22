#Requires -Version 7.0
# Existing checkout commands retain the same literal parser and exit codes.
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/lait.ps1" @args
exit $LASTEXITCODE
