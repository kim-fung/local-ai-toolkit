#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal,[switch]$SelfTest)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required (-RunLocal)'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {Block 'requires Windows x64 PowerShell 7'}
if (!$SelfTest -and ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {Block 'Compact requires AVX2'}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$base=Resolve-AssetRoot (Join-Path $env:TEMP 'windows-local-ai')
$work=Join-Path $base "quality-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $mode='selftest'
    if (!$SelfTest) {
        $mode='evaluate'
        $pack=Resolve-AssetRoot "$base/models"
        foreach ($item in (Select-Assets Compare)) {
            $source=Join-Path $pack $item.name
            $copy=Join-Path $work $item.name
            try {Assert-Asset $item $source} catch {Block $_.Exception.Message}
            [IO.File]::Copy($source,$copy,$false)
            Assert-Asset $item $copy
        }
    }
    $sources=@("$PSScriptRoot/Fixtures.cs","$PSScriptRoot/Quality.cs","$PSScriptRoot/Program.cs","$PSScriptRoot/../pretrained/Retrieval.cs")
    Invoke-CachedRuntime -Work $work -AppArgs $mode -Sources $sources
} finally {Remove-Item -LiteralPath $work -Recurse -Force}
