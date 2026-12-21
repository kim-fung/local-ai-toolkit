#Requires -Version 7.0
param([string]$Directory, [ValidateSet('Vision','Retrieval','Compact','Compare')][string]$Task='Vision',
      [switch]$RunLocal, [switch]$SelfTest)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required (-RunLocal)'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    Block 'requires Windows x64 PowerShell 7'
}
. "$PSScriptRoot/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$Task=switch($Task){'Vision'{'Vision'} 'Compact'{'Compact'} 'Compare'{'Compare'} 'Retrieval'{'Retrieval'}}
if (!$SelfTest -and $Task -in 'Compact','Compare' -and ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {Block 'Compact requires AVX2'}
$temp=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/pretrained-$([guid]::NewGuid())"
Assert-LocalRuntimePath $temp
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    $mode=if ($SelfTest) {'selftest'} else {'infer'}
    if (!$SelfTest) {
        if (!$Directory) {Block 'select a pre-staged -Directory; no automatic download'}
        $root=Resolve-AssetRoot $Directory
        $inputs=@(Select-Assets $Task)
        foreach($item in $inputs){
            $original=Join-Path $root $item.name
            $local=Join-Path $temp $item.name
            try {Assert-Asset $item $original} catch {Block $_.Exception.Message}
            [IO.File]::Copy($original,$local,$false)
            Assert-Asset $item $local
        }
    }
    Invoke-CachedRuntime -Work $temp -AppArgs $mode,$Task -Sources "$PSScriptRoot/Program.cs","$PSScriptRoot/Vision.cs","$PSScriptRoot/Retrieval.cs"
} finally {Remove-Item -LiteralPath $temp -Recurse -Force}
