#Requires -Version 7.0
param([ValidateSet('Vision','Retrieval','Compact','Compare')][string]$Task='Vision',
      [hashtable]$App=@{}, [switch]$RunLocal)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/contract.ps1"
. "$PSScriptRoot/metadata.ps1"
. "$PSScriptRoot/../pretrained/assets.ps1"

$expected = Get-Contract $Task
$declared = $expected.Clone()
foreach ($key in $App.psbase.Keys) {$declared[$key]=$App[$key]}
try {
    Assert-Contract $expected $declared 'App configuration'
} catch {Write-Output "BLOCKED: $($_.Exception.Message)"; exit 2}
if (!$RunLocal) {Write-Output 'BLOCKED: use -RunLocal to inspect staged assets'; exit 2}
if (!$IsWindows) {Write-Output 'BLOCKED: requires Windows local storage'; exit 2}

$streams = @{}
$reason = 'Check the fixed local staging directory and pretrained asset plan'
try {
    $root = Resolve-AssetRoot "$env:TEMP/windows-local-ai/models"
    $items = @(Select-Assets $Task)
    foreach ($item in $items) {
        $path = Join-Path $root $item.name
        $reason = "Restore pinned $($item.name) in models (regular file, exact size and SHA-256)"
        try {Assert-Asset $item $path} catch {
            if ($_.Exception.Message -match '^(Missing|Wrong type or size|Wrong digest):') {
                $reason = "$($_.Exception.Message). $reason"
            }
            throw
        }
        $stream = [IO.File]::OpenRead($path)
        $streams[$item.name] = $stream
        # Verify the exact read-only handle used for parsing, even after a path swap.
        if ((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -cne $item.sha256) {throw $reason}
        $stream.Position = 0
    }
    $reason = 'Review the selected export and companion against the asset plan'
    $reader = [IO.StreamReader]::new($streams[$expected.Companion])
    try {
        $lines = @($reader.ReadToEnd() -split '\r?\n')
        if ($lines[-1] -eq '') {$lines=$lines[0..($lines.Count-2)]}
    }
    finally {$reader.Dispose()}
    try {Assert-Companion $expected $lines} catch {$reason=$_.Exception.Message; throw}
    Write-Output "$($expected.Companion): $($lines.Count) entries; order verified"
    foreach ($model in $expected.Model,$expected.Pair) {
        if (!$model) {continue}
        $reason = "Review ONNX metadata for $model against the supported pinned exports"
        $ports = @(Read-Ports $streams[$model])
        $observed = @{
            Inputs=@($ports.Where({$_.Id -eq 11}).Signature)
            Outputs=@($ports.Where({$_.Id -eq 12}).Signature)
        }
        Write-Output "${model}: $($observed.Inputs -join '; ') -> $($observed.Outputs -join '; ')"
        try {Assert-Contract @{Inputs=$declared.Inputs; Outputs=$declared.Outputs} $observed "Restore pinned $model with matching ports"}
        catch {$reason=$_.Exception.Message; throw}
    }
    Write-Output "PASS: $Task metadata and pins match; declared preprocessing: $($declared.Preprocess)"
} catch {Write-Output "BLOCKED: $reason"; exit 2}
finally {foreach ($stream in $streams.Values) {$stream.Dispose()}}
exit 0
