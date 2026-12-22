#Requires -Version 7.5
[CmdletBinding()]param([string]$Work,[string]$Library,[switch]$AllowUserImage)
$ErrorActionPreference='Stop'
if (!$AllowUserImage) {throw 'Caption worker requires -AllowUserImage'}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../local-caption/assets.ps1"
$Work=Resolve-AssetRoot $Work
$scratch=Resolve-AssetRoot "$env:TEMP/windows-local-ai"
if ([IO.Path]::GetDirectoryName($Work) -ne $scratch -or [IO.Path]::GetFileName($Work) -notmatch '^caption-[a-f0-9-]{36}$') {Block 'Expected private scratch'}
$entries=@(Get-ChildItem -LiteralPath $Work -Force)
if ($entries.Count -ne 1 -or $entries[0].Name -cne 'selected.rgb' -or $entries[0].PSIsContainer -or
    $entries[0].LinkType -or $entries[0].Length -ne 150528) {Block 'Expected one RGB crop'}
Assert-LocalRuntimePath "$Work/selected.rgb"
$stopFile=Join-Path (Resolve-AssetRoot $Library) 'images.cancel'
Assert-LocalRuntimePath $stopFile
if ([IO.File]::Exists($stopFile)) {exit 2}
Copy-CaptionAssets $Work
if ([IO.File]::Exists($stopFile)) {exit 2}
Invoke-CachedRuntime -Work $Work -Sources "$PSScriptRoot/../local-caption/Caption.cs","$PSScriptRoot/Provisional.cs" -AppArgs 'allow-user-image',$stopFile
