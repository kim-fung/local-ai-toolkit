#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
# Semantic.Run attaches the child to a kill-on-close job before releasing stdin.
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
function Block($reason) { exit 2 }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$root = Resolve-AssetRoot (Join-Path $env:TEMP 'local-ai-toolkit/models')
$work = Join-Path $PSScriptRoot ".local/worker-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $env:TEMP = $env:TMP = $work
    $env:DOTNET_CLI_HOME = $work
    foreach ($item in (Select-Assets Retrieval)) {
        $source = Join-Path $root $item.name
        $copy = Join-Path $work $item.name
        Assert-Asset $item $source
        [IO.File]::Copy($source, $copy, $false)
        Assert-Asset $item $copy
    }
    Invoke-CachedRuntime -Work $work -Sources "$PSScriptRoot/../knowledge-explorer/Worker.cs","$PSScriptRoot/../pretrained/Retrieval.cs"
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
