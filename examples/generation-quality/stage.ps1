#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([Parameter(Mandatory)][ValidateSet('Small','Medium','Hybrid')][string]$Model, [switch]$RunLocal)
$ErrorActionPreference='Stop'
function Block($reason) { "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) {Block 'opt-in required'}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {Block 'Windows x64 required'}
. "$PSScriptRoot/../ort-runtime.ps1"
$qwen="$PSScriptRoot/../cached-qwen"
$entry=(Import-PowerShellDataFile -LiteralPath "$qwen/pins.psd1")[$Model]
$source=Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($entry.Folder)"
$work=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/quality-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
Assert-LocalRuntimePath $source
$required=128MB
foreach ($name in $entry.Files.Keys) {
    if ($name -cnotin 'genai_config.json','tokenizer.json','model.onnx','model.onnx.data') {Block 'invalid manifest'}
    $file=Join-Path $source $name
    Assert-LocalRuntimePath $file
    if (![IO.File]::Exists($file)) {Block 'missing model file'}
    $info=Get-Item -LiteralPath $file -Force
    if ($info.LinkType -or ($info.Attributes -band [IO.FileAttributes]::Offline) -or
        (Get-FileHash -LiteralPath $file).Hash -cne $entry.Files[$name]) {Block 'unverified model file'}
    $required+=$info.Length
}
if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work)).AvailableFreeSpace -lt $required) {Block 'insufficient space'}
New-Item -ItemType Directory -Path $work | Out-Null
try {
    foreach ($name in $entry.Files.Keys) {
        $dest=Join-Path $work $name
        [IO.File]::Copy((Join-Path $source $name),$dest,$false)
        if ((Get-FileHash -LiteralPath $dest).Hash -cne $entry.Files[$name]) {Block 'staging changed'}
    }
    $sources=@("$qwen/Tokenizer.cs","$qwen/Generate.cs","$PSScriptRoot/Corpus.cs","$PSScriptRoot/Program.cs")
    Invoke-CachedRuntime -Work $work -AppArgs 'quality' -Sources $sources
} finally {Remove-Item -LiteralPath $work -Recurse -Force}
