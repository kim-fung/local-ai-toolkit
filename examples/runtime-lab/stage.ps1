#Requires -Version 7.4
[CmdletBinding(PositionalBinding=$false)]
param([ValidateSet('Small','Medium','Return')][string]$Route, [switch]$RunLocal)
$ErrorActionPreference='Stop'
function Block($reason) { 'blocked'; exit 2 }
if (!$RunLocal -or !$Route -or !$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { Block }
try {
    . "$PSScriptRoot/../ort-runtime.ps1"
    $qwen="$PSScriptRoot/../cached-qwen"
    $model=if ($Route -eq 'Return') {'Small'} else {$Route}
    $entry=(Import-PowerShellDataFile -LiteralPath "$qwen/pins.psd1")[$model]
    $source=Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($entry.Folder)"
    $work=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/runtime-$([guid]::NewGuid())"
    Assert-LocalRuntimePath $work
    Assert-LocalRuntimePath $source
    $size=128MB
    foreach ($name in $entry.Files.Keys) {
        if ($name -cnotin 'genai_config.json','tokenizer.json','model.onnx','model.onnx.data') {Block}
        $file=Join-Path $source $name
        Assert-LocalRuntimePath $file
        $info=Get-Item -LiteralPath $file -Force
        if ($info.LinkType -or ($info.Attributes -band [IO.FileAttributes]::Offline) -or
            (Get-FileHash -LiteralPath $file).Hash -cne $entry.Files[$name]) {Block}
        $size+=$info.Length
    }
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work)).AvailableFreeSpace -lt $size) {Block}
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        foreach ($name in $entry.Files.Keys) {
            $dest=Join-Path $work $name
            [IO.File]::Copy((Join-Path $source $name),$dest,$false)
            if ((Get-FileHash -LiteralPath $dest).Hash -cne $entry.Files[$name]) {Block}
        }
        Invoke-CachedRuntime -Work $work -AppArgs $Route -Sources @(
            "$qwen/Tokenizer.cs","$qwen/Generate.cs","$PSScriptRoot/Program.cs")
    } finally {Remove-Item -LiteralPath $work -Recurse -Force}
} catch {Block}
