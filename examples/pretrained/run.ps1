#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([string]$Directory, [ValidateSet('Vision','Retrieval','Compact','Compare')][string]$Task='Vision',
      [switch]$RunLocal, [switch]$SelfTest, [switch]$Ask, [string]$ImageFile)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required (-RunLocal)'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    Block 'requires Windows x64 PowerShell 7'
}
. "$PSScriptRoot/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$Task=switch($Task){'Vision'{'Vision'} 'Compact'{'Compact'} 'Compare'{'Compare'} 'Retrieval'{'Retrieval'}}
$image=$PSBoundParameters.ContainsKey('ImageFile')
if ($image -and ($SelfTest -or $Ask -or $Task -ne 'Vision')) {Block 'use -ImageFile only with Vision'}
if ($Ask -and ($SelfTest -or $Task -notin 'Retrieval','Compact')) {Block 'use -Ask only with Retrieval or Compact'}
if (!$SelfTest -and $Task -in 'Compact','Compare' -and ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {Block 'Compact requires AVX2'}
$temp=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/pretrained-$([guid]::NewGuid())"
Assert-LocalRuntimePath $temp
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    $mode=if ($SelfTest) {'selftest'} elseif ($Ask) {'ask'} elseif ($image) {'image'} else {'infer'}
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
        if ($image) {
            if ($ImageFile -notmatch '^[a-z]:[\\/]' -or $ImageFile.Substring(2) -match ':|~|[. ](\\|$)' -or $ImageFile -notmatch '\.ppm\z') {
                Block 'provide a local absolute .ppm path'
            }
            Assert-LocalRuntimePath $ImageFile
            $source=Get-Item -LiteralPath $ImageFile -Force -ErrorAction SilentlyContinue
            if (!$source -or $source.PSIsContainer -or $source.LinkType -or $source.Length -ne 150543) {Block 'expected a regular 224 x 224 P6 fixture'}
            [IO.File]::Copy($source.FullName,(Join-Path $temp 'input.ppm'),$false)
        }
    }
    Invoke-CachedRuntime -Work $temp -AppArgs $mode,$Task -Sources "$PSScriptRoot/Program.cs","$PSScriptRoot/Vision.cs","$PSScriptRoot/Retrieval.cs"
} finally {Remove-Item -LiteralPath $temp -Recurse -Force}
