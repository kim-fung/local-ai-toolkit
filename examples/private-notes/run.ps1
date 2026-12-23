#Requires -Version 7.2
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal, [switch]$Manual, [switch]$Demo)
$ErrorActionPreference='Stop'
function Block($reason) { "Blocked: $reason. Try ./run.ps1 -Manual without a model."; exit 2 }
if ($RunLocal.IsPresent -eq $Manual.IsPresent) { Block 'choose -RunLocal or -Manual' }
if ($Manual) {
    Add-Type -LiteralPath "$PSScriptRoot/Notes.cs"
    [PrivateNotes]::Review($null,$Demo.IsPresent)
    exit 0
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {Block 'Windows x64 required'}
. "$PSScriptRoot/../ort-runtime.ps1"
$qwen="$PSScriptRoot/../cached-qwen"
$entry=(Import-PowerShellDataFile -LiteralPath "$qwen/pins.psd1").Medium
$source=Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($entry.Folder)"
$work=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/private-notes-$([guid]::NewGuid())"
try {
    Assert-LocalRuntimePath $work
    $required=128MB
    foreach ($name in 'genai_config.json','tokenizer.json','model.onnx') {
        $file=Join-Path $source $name
        Assert-LocalRuntimePath $file
        if (![IO.File]::Exists($file)) {Block 'missing cached model'}
        $info=Get-Item -LiteralPath $file -Force
        if ($info.LinkType -or ($info.Attributes -band [IO.FileAttributes]::Offline) -or
            (Get-FileHash -LiteralPath $file).Hash -cne $entry.Files[$name]) {Block 'unverified model'}
        $required+=$info.Length
    }
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work)).AvailableFreeSpace -lt $required) {Block 'insufficient space'}
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        foreach ($name in 'genai_config.json','tokenizer.json','model.onnx') {
            $dest=Join-Path $work $name
            [IO.File]::Copy((Join-Path $source $name),$dest,$false)
            if ((Get-FileHash -LiteralPath $dest).Hash -cne $entry.Files[$name]) {Block 'staging changed'}
        }
        $sources=@("$qwen/Tokenizer.cs","$qwen/Generate.cs","$PSScriptRoot/Notes.cs","$PSScriptRoot/Program.cs")
        $mode=if ($Demo) {'demo'} else {'review'}
        Invoke-CachedRuntime -Work $work -AppArgs $mode -Sources $sources
    } finally {Remove-Item -LiteralPath $work -Recurse -Force}
} catch {Block 'local runtime unavailable'}
