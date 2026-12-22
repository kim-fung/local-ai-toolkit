#Requires -Version 7.0
$ErrorActionPreference='Stop'
# Do not launch any descendants until the parent has assigned our Windows job.
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
function Block($reason) { exit 2 }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { exit 2 }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$root=Resolve-AssetRoot (Join-Path $env:TEMP 'windows-local-ai/models')
# Semantic.Run supplies this private work path and cleans it on cancellation.
$work=$env:EXPLORER_ANSWER_WORK
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    foreach ($item in (Select-Assets Retrieval)) {
        $source=Join-Path $root $item.name
        $copy=Join-Path $work $item.name
        Assert-Asset $item $source
        [IO.File]::Copy($source,$copy,$false)
        Assert-Asset $item $copy
    }
    Invoke-CachedRuntime -Work $work -Sources "$PSScriptRoot/Encoder.cs","$PSScriptRoot/../pretrained/Retrieval.cs"
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
