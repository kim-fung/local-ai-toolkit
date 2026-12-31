#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$words = @($args)
if (!$words.Count -or ($words.Count -eq 1 -and $words[0] -eq '-RunLocal')) { $words = @('sample') }
elseif ($words.Count -eq 1 -and $words[0] -eq '-Smoke') { $words = @('smoke') }
# Builds first when something changed.
$null = & "$PSScriptRoot/build.ps1"
dotnet "$PSScriptRoot/bin/Desk.dll" @words
exit $LASTEXITCODE
