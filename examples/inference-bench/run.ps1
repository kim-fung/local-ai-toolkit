#Requires -Version 7.0
[CmdletBinding()]
param([switch]$RunLocal, [string]$Directory)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required (-RunLocal)'}
if (!$Directory) {Block 'select a pre-staged -Directory'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64' -or
    ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {Block 'requires Windows x64 and AVX2'}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
try { $root=Resolve-AssetRoot $Directory } catch { Block 'invalid local evaluation folder' }
$items=@(Select-Assets Compare)
foreach ($item in $items) {
    try { Assert-Asset $item (Join-Path $root $item.name) } catch { Block "check staged $($item.name)" }
}
$work=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/inference-bench-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    foreach ($item in $items) {
        $copy=Join-Path $work $item.name
        [IO.File]::Copy((Join-Path $root $item.name),$copy,$false)
        Assert-Asset $item $copy
    }
    Invoke-CachedRuntime -Work $work -AppArgs 'compare' -Sources "$PSScriptRoot/Program.cs","$PSScriptRoot/../pretrained/Retrieval.cs"
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
