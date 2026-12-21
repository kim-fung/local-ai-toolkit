param([switch]$RunLocal, [string]$Batch, [string]$Classify, [switch]$Train)
$ErrorActionPreference = 'Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) { Block 'opt-in required (-RunLocal)' }
if ($Train -and ($PSBoundParameters.ContainsKey('Batch') -or $PSBoundParameters.ContainsKey('Classify'))) {
    Write-Output 'FAIL: use -Train alone with -RunLocal'
    exit 1
}
if ($PSBoundParameters.ContainsKey('Batch') -and $PSBoundParameters.ContainsKey('Classify')) {
    Write-Output 'FAIL: choose either -Batch or -Classify'
    exit 1
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    Block 'requires Windows x64 PowerShell 7'
}

. "$PSScriptRoot/../ort-runtime.ps1"
$temp = Join-Path $env:TEMP "winml-$([guid]::NewGuid())"
Assert-LocalRuntimePath $temp
$null = New-Item -ItemType Directory -Path $temp
try {
    $appArgs = @('--run-local')
    if ($Train) { $appArgs += '--train' }
    if ($PSBoundParameters.ContainsKey('Batch')) { $appArgs += "--batch=$Batch" }
    if ($PSBoundParameters.ContainsKey('Classify')) { $appArgs += "--classify=$Classify" }
    Invoke-CachedRuntime -Work $temp -AppArgs $appArgs -Sources "$PSScriptRoot/Smoke.cs","$PSScriptRoot/Trained.cs"
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force
}
