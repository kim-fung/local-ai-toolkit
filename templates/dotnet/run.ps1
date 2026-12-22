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
$stamp = "$PSScriptRoot/bin/Desk.source.sha256"
$sourceHash = (Get-FileHash -LiteralPath "$PSScriptRoot/Program.cs" -Algorithm SHA256).Hash
$assemblyHash = (Get-FileHash -LiteralPath "$PSScriptRoot/bin/Desk.dll" -Algorithm SHA256).Hash
if (![IO.File]::Exists($stamp) -or [IO.File]::ReadAllText($stamp) -cne "$sourceHash $assemblyHash") {
    throw 'Program.cs changed, DLL differs or build record missing. Review the source and run ./build.ps1 in the generated folder before retrying.'
}
$mode = if ($Smoke) { 'smoke' } elseif ($RunLocal) { 'local' } else { 'sample' }
dotnet "$PSScriptRoot/bin/Desk.dll" $goal $mode @extra
if ($LASTEXITCODE -eq 2) { exit 2 }
if ($LASTEXITCODE) { throw 'Console starter failed.' }
