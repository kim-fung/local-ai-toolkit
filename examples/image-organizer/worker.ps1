#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Work,[Parameter(Mandatory)][string]$Directory,
      [Parameter(Mandatory)][string]$StopFile,[switch]$RunLocal)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required'}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$Work=Resolve-AssetRoot $Work
$scratch=Resolve-AssetRoot "$env:TEMP/local-ai-toolkit"
if ([IO.Path]::GetDirectoryName($Work) -ne $scratch -or [IO.Path]::GetFileName($Work) -notmatch '^organizer-[a-f0-9-]{36}$') {Block 'Expected private scratch'}
foreach ($file in Get-ChildItem -LiteralPath $Work -Force) {
    if ($file.Name -cnotmatch '^[A-F0-9]{64}\.rgb$' -or $file.LinkType -or $file.Length -ne 150528) {Block 'Unexpected scratch file'}
}
$root=Resolve-AssetRoot $Directory
foreach ($item in Select-Assets Vision) {
    $source=Join-Path $root $item.name
    $copy=Join-Path $Work $item.name
    Assert-Asset $item $source
    [IO.File]::Copy($source,$copy,$false)
    Assert-Asset $item $copy
}
Invoke-CachedRuntime -Work $Work -Sources "$PSScriptRoot/Classify.cs","$PSScriptRoot/../pretrained/Vision.cs" -AppArgs $StopFile
