#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([ValidateSet('Small','Medium','Hybrid')][string]$Model='Small',
      [ValidateSet('Inspect','Generate','Knowledge','Conversation')][string]$Mode='Inspect', [switch]$RunLocal)
$ErrorActionPreference='Stop'
function Block($reason) { "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required (-RunLocal); no cache inspected'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {Block 'Windows x64 required'}
. "$PSScriptRoot/../ort-runtime.ps1"
$pins=Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/pins.psd1"
$entry=$pins[$Model]
$source=Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($entry.Folder)"
$work=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/qwen-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
Assert-LocalRuntimePath $source
$required=128MB
$knowledge=$Mode -in 'Knowledge','Conversation'
if ($knowledge) {
    . "$PSScriptRoot/../pretrained/assets.ps1"
    try {
        $pack=Resolve-AssetRoot (Join-Path $env:TEMP 'windows-local-ai/models')
        $assets=Select-Assets Retrieval
        foreach ($item in $assets) {
            $path=Join-Path $pack $item.name
            Assert-LocalRuntimePath $path
            if ([IO.File]::Exists($path) -and ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::Offline)) {Block 'offline asset'}
            Assert-Asset $item $path
            $required+=$item.bytes
        }
    } catch {Block 'missing or unverified MiniLM assets; no acquisition'}
}
foreach ($name in $entry.Files.Keys) {
    if ($name -cnotin 'genai_config.json','tokenizer.json','model.onnx','model.onnx.data') {Block 'invalid manifest'}
    $file=Join-Path $source $name
    Assert-LocalRuntimePath $file
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) {Block "missing $name; no acquisition"}
    $info=Get-Item -LiteralPath $file -Force
    if ($info.LinkType -or ($info.Attributes -band [IO.FileAttributes]::Offline) -or (Get-FileHash -LiteralPath $file).Hash -cne $entry.Files[$name]) {Block "unverified $name"}
    $required+=$info.Length
}
if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work)).AvailableFreeSpace -lt $required) {Block 'insufficient local staging space'}
New-Item -ItemType Directory -Path $work | Out-Null
try {
    foreach ($name in $entry.Files.Keys) {
        $dest=Join-Path $work $name
        [IO.File]::Copy((Join-Path $source $name),$dest,$false)
        if ((Get-FileHash -LiteralPath $dest).Hash -cne $entry.Files[$name]) {Block 'staging changed'}
    }
    "Verified $($entry.Folder); CPU requested; no accelerator trace."
    $sources=@("$PSScriptRoot/Tokenizer.cs","$PSScriptRoot/Generate.cs")
    if ($knowledge) {
        foreach ($item in $assets) {
            $dest=Join-Path $work $item.name
            [IO.File]::Copy((Join-Path $pack $item.name),$dest,$false)
            try {Assert-Asset $item $dest} catch {Block 'MiniLM staging changed'}
        }
        $sources+=@("$PSScriptRoot/../pretrained/Retrieval.cs","$PSScriptRoot/../knowledge/Program.cs","$PSScriptRoot/../knowledge/Knowledge.cs")
    } else {$sources+="$PSScriptRoot/Program.cs"}
    Invoke-CachedRuntime -Work $work -AppArgs $Mode.ToLowerInvariant() -Sources $sources
} finally {Remove-Item -LiteralPath $work -Recurse -Force}
