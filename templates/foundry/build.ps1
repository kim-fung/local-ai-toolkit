#Requires -Version 7.0
param([string]$Feed, [ValidateSet('x64','arm64')][string]$Architecture)
$ErrorActionPreference = 'Stop'
$source = @()
$target = @()
if ($Feed) { $source += '--source', (Resolve-Path -LiteralPath $Feed).Path }
if ($Architecture) { $target += "-p:RuntimeIdentifier=win-$Architecture" }
dotnet restore "$PSScriptRoot/Desk.csproj" @source @target
if ($LASTEXITCODE) { throw 'Restore failed. Check your NuGet feed, or pass -Feed with a folder of packages.' }
dotnet build "$PSScriptRoot/Desk.csproj" -c Release --no-restore @target
if ($LASTEXITCODE) { throw 'Build failed.' }
