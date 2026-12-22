#Requires -Version 7.0
param([switch]$Smoke, [switch]$RunLocal)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath "$PSScriptRoot/bin/Desk.dll")) { & "$PSScriptRoot/build.ps1" }
$goal = [IO.File]::ReadAllText("$PSScriptRoot/capability.txt").Trim()
if ($goal -cnotin 'chat','vision','search','knowledge') { throw 'Unsupported capability.' }
$mode = if ($Smoke) { 'smoke' } elseif ($RunLocal) { 'local' } else { 'sample' }
dotnet "$PSScriptRoot/bin/Desk.dll" $goal $mode
if ($LASTEXITCODE -eq 2) { exit 2 }
if ($LASTEXITCODE) { throw 'Console starter failed.' }
