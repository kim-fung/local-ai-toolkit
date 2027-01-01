#Requires -Version 7.0
# Read-only model inventory: no inference, downloads, copying or directory scans.
$ErrorActionPreference = 'Stop'
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../local-caption/assets.ps1"

function Test-Pins($folder,$pins) {
    [long]$bytes=0
    try {
        foreach ($name in $pins.Keys) {
            $path = Join-Path $folder $name
            Assert-LocalRuntimePath $path
            if (![IO.File]::Exists($path)) { return 'Missing files' }
            if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::Offline) { return 'Not local' }
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $pins[$name]) { return 'Hash mismatch' }
            $bytes+=(Get-Item -LiteralPath $path -Force).Length
        }
        return "Files verified|$bytes"
    } catch { return 'Cannot verify' }
}

function Test-Evaluation($task) {
    try {
        $folder = Resolve-AssetRoot (Join-Path $env:TEMP 'local-ai-toolkit/models')
        $pins = @{}
        foreach ($item in (Select-Assets $task)) { $pins[$item.name]=$item.sha256 }
        if (!$pins.Count) { return 'Cannot verify' }
        Test-Pins $folder $pins
    } catch { return 'Cannot verify' }
}

$caption = @{}
foreach ($name in $files.Keys) { $caption[$name]=$files[$name][1] }
@{
    MiniLM = Test-Evaluation Retrieval
    MobileNet = Test-Evaluation Vision
    'ViT-GPT-2' = Test-Pins $root $caption
} | ConvertTo-Json -Compress
