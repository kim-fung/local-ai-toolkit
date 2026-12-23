#Requires -Version 7.0
param([ValidateSet('Retrieval','Vision','Caption')][string]$Mode)
$ErrorActionPreference='Stop'
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
function Block($reason) { exit 2 }
. "$PSScriptRoot/../ort-runtime.ps1"
$work=$env:EXPLORER_ANSWER_WORK
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $pre="$PSScriptRoot/../pretrained"
    if ($Mode -eq 'Caption') {
        . "$PSScriptRoot/../local-caption/assets.ps1"
        Copy-CaptionAssets $work
        $sources="$PSScriptRoot/../local-caption/Caption.cs","$PSScriptRoot/Workers/Describe.cs","$PSScriptRoot/Drawing.cs"
    } else {
        . "$pre/assets.ps1"
        $assets=Resolve-AssetRoot (Join-Path $env:TEMP 'local-ai-toolkit/models')
        foreach ($item in (Select-Assets $Mode)) {
            $path=Join-Path $assets $item.name
            $copy=Join-Path $work $item.name
            Assert-Asset $item $path
            [IO.File]::Copy($path,$copy,$false)
            Assert-Asset $item $copy
        }
        if ($Mode -eq 'Vision') {
            $sources="$pre/Vision.cs","$PSScriptRoot/Workers/Classify.cs","$PSScriptRoot/Drawing.cs"
        } else {
            $sources="$pre/Retrieval.cs","$PSScriptRoot/../knowledge-explorer/Worker.cs"
        }
    }
    $env:TEMP=$env:TMP=$env:DOTNET_CLI_HOME=$work
    Invoke-CachedRuntime -Work $work -Sources $sources
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
