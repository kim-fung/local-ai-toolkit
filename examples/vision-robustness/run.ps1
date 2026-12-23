#Requires -Version 7.0
[CmdletBinding()]
param([switch]$RunLocal, [switch]$SelfTest, [string]$Directory)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required (-RunLocal)'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    Block 'requires Windows x64 PowerShell 7'
}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$mode=if ($SelfTest) {'selftest'} else {'infer'}
if (!$SelfTest) {
    if (!$Directory) {Block 'select a pre-staged -Directory; no automatic download'}
    try {
        $root=Resolve-AssetRoot $Directory
        $inputs=@(Select-Assets Vision)
        foreach ($item in $inputs) {Assert-Asset $item (Join-Path $root $item.name)}
    } catch {Block $_.Exception.Message}
}
if ($env:TEMP -notmatch '^[a-z]:[\\/]') {Block 'requires an absolute local TEMP directory'}
try {
    $scratch=Resolve-AssetRoot ([IO.Path]::Combine($env:TEMP,'local-ai-toolkit'))
} catch {Block 'requires fixed local scratch outside the checkout without links'}
$work=Join-Path $scratch "vision-robustness-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    Assert-LocalRuntimePath $work
    if (!$SelfTest) {
        foreach ($item in $inputs) {
            $local=Join-Path $work $item.name
            [IO.File]::Copy((Join-Path $root $item.name),$local,$false)
            Assert-Asset $item $local
        }
    }
    Invoke-CachedRuntime -Work $work -AppArgs $mode -Sources "$PSScriptRoot/Program.cs","$PSScriptRoot/../pretrained/Vision.cs"
} finally {Remove-Item -LiteralPath $work -Recurse -Force}
