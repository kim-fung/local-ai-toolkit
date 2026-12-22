#Requires -Version 7.0
param([ValidateSet('Medium','Small')][string]$Size='Medium')
$ErrorActionPreference='Stop'
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
function Block($reason) { exit 2 }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { exit 2 }
. "$PSScriptRoot/../ort-runtime.ps1"
$qwen="$PSScriptRoot/../cached-qwen"
$entry=(Import-PowerShellDataFile -LiteralPath "$qwen/pins.psd1")[$Size]
$source=Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($entry.Folder)"
$work=$env:EXPLORER_ANSWER_WORK
Assert-LocalRuntimePath $work
$names=$entry.Files.Keys
$required=128MB
foreach ($name in $names) {
    $file=Join-Path $source $name
    Assert-LocalRuntimePath $file
    $info=Get-Item -LiteralPath $file -Force
    if (($info.Attributes -band [IO.FileAttributes]::Offline) -or (Get-FileHash -LiteralPath $file).Hash -cne $entry.Files[$name]) { exit 2 }
    $required+=$info.Length
}
if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work)).AvailableFreeSpace -lt $required) { exit 2 }
New-Item -ItemType Directory -Path $work | Out-Null
try {
    foreach ($name in $names) {
        $copy=Join-Path $work $name
        [IO.File]::Copy((Join-Path $source $name),$copy,$false)
        if ((Get-FileHash -LiteralPath $copy).Hash -cne $entry.Files[$name]) { exit 2 }
    }
    $env:TEMP=$env:TMP=$env:DOTNET_CLI_HOME=$work
    Invoke-CachedRuntime -Work $work -Sources "$PSScriptRoot/Workers/Chat.cs","$qwen/Tokenizer.cs","$qwen/Generate.cs"
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
