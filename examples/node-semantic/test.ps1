#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
& node "$PSScriptRoot/check.cjs"
if ($LASTEXITCODE -or !$RunLocal) { exit $LASTEXITCODE }
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { Block 'Windows x64 required' }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$base=Resolve-AssetRoot (Join-Path $env:TEMP 'windows-local-ai')
$pack=Resolve-AssetRoot "$base/models"
$session=[guid]::NewGuid().ToString()
$work=Join-Path $base "node-semantic-$session"
Assert-LocalRuntimePath $work
New-Item -ItemType Directory -Path $work | Out-Null
try {
    foreach ($item in (Select-Assets Retrieval)) {
        $source=Join-Path $pack $item.name
        $copy=Join-Path $work $item.name
        try {
            Assert-Asset $item $source
            [IO.File]::Copy($source,$copy,$false)
            Assert-Asset $item $copy
        } catch { Block "missing or invalid approved asset: $($item.name)" }
    }
    # Invoke-CachedRuntime exits its script after running the compiled entry point.
    & "$PSScriptRoot/compile.ps1" -RunLocal -Session $session
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    & node "$PSScriptRoot/check.cjs" --local $session
    exit $LASTEXITCODE
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
