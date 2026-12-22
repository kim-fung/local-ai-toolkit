#Requires -Version 7.0
param([switch]$Smoke, [switch]$RunLocal, [string]$Query)
$ErrorActionPreference = 'Stop'
$goal = [IO.File]::ReadAllText("$PSScriptRoot/capability.txt").Trim()
if ($goal -cnotin 'chat','vision','search','knowledge') { throw 'Unsupported capability.' }
$extra = @()
if ($PSBoundParameters.ContainsKey('Query')) {
    if ($goal -ne 'search' -or $Smoke) { throw 'Use -Query with the search starter without -Smoke.' }
    if ([string]::IsNullOrWhiteSpace($Query)) { throw 'Enter some text to search.' }
    $extra = @($Query)
}
if (!(Test-Path -LiteralPath "$PSScriptRoot/bin/Desk.dll")) { & "$PSScriptRoot/build.ps1" }
$mode = if ($Smoke) { 'smoke' } elseif ($RunLocal) { 'local' } else { 'sample' }
dotnet "$PSScriptRoot/bin/Desk.dll" $goal $mode @extra
if ($LASTEXITCODE -eq 2) { exit 2 }
if ($LASTEXITCODE) { throw 'Console starter failed.' }
