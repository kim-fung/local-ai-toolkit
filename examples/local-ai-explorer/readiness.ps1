#Requires -Version 7.0
# Read-only model inventory: no inference, downloads, copying or directory scans.
$ErrorActionPreference = 'Stop'
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../local-caption/assets.ps1"

function Test-Pins($folder,$pins) {
    try {
        foreach ($name in $pins.Keys) {
            $path = Join-Path $folder $name
            Assert-LocalRuntimePath $path
            if (![IO.File]::Exists($path)) { return 'Missing files' }
            if ([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::Offline) { return 'Not local' }
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $pins[$name]) { return 'Hash mismatch' }
        }
        return 'Files verified'
    } catch { return 'Cannot verify' }
}

function Test-Evaluation($task) {
    try {
        $folder = Resolve-AssetRoot (Join-Path $env:TEMP 'windows-local-ai/models')
        $pins = @{}
        foreach ($item in (Select-Assets $task)) { $pins[$item.name]=$item.sha256 }
        if (!$pins.Count) { return 'Cannot verify' }
        Test-Pins $folder $pins
    } catch { return 'Cannot verify' }
}

$qwen = (Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/../cached-qwen/pins.psd1").Medium
$caption = @{}
foreach ($name in $files.Keys) { $caption[$name]=$files[$name][1] }
@{
    Qwen = Test-Pins (Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($qwen.Folder)") $qwen.Files
    MiniLM = Test-Evaluation Retrieval
    MobileNet = Test-Evaluation Vision
    Caption = Test-Pins $root $caption
} | ConvertTo-Json -Compress
