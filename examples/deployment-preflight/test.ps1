#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$preflight = "$PSScriptRoot/preflight.ps1"

function Check($arguments, $code, $expected) {
    $output = & $preflight @arguments
    $actual = $LASTEXITCODE
    $text = $output -join "`n"
    if ($actual -ne $code -or $text -notmatch $expected -or ($code -eq 2 -and $text -match 'CANDIDATE')) {
        throw "Expected exit $code and $expected; got $actual and $text"
    }
}

Check @{ Scenario = 'long-context' } 2 '^BLOCKED: memory.*3072.*2048'
Check @{} 0 '^CANDIDATE: SampleReader-1.*640.*1536.*manual'
$combined = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/long-context.psd1"
$combined.RedistributionApproved = $false
Check @{ Plan = $combined } 2 '(?ms)^(?=.*^BLOCKED: rights:)(?=.*^BLOCKED: memory:)'

function Reject($field, $value, $reason) {
    $plan = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/compact.psd1"
    $plan[$field] = $value
    Check @{ Plan = $plan } 2 "^BLOCKED: ${reason}: .+"
}

Reject UseApproved $false rights
Reject RedistributionApproved 'true' rights
Reject Delivery 'first-run' network
Reject RequiresNetwork $true network
Reject RequiresNetwork 'false' network
Reject Target 'win-arm64' target
Reject Runtime 'ReaderGPU-2' target
Reject FileMiB 769 storage
Reject PeakMiB 2049 memory
Reject PeakMiB 0 memory
Reject PeakMiB '1024' memory
Reject Fallback 'cloud' fallback
Reject Fallback 'none' fallback

$plan = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/compact.psd1"
$plan.FileMiB = 768
$plan.PeakMiB = 2048
Check @{ Plan = $plan } 0 'CANDIDATE: .*768.*2048'
foreach ($key in @($plan.Keys)) {
    $partial = $plan.Clone()
    $partial.Remove($key)
    Check @{ Plan = $partial } 2 '^BLOCKED: .+'
}
'PASS: synthetic deployment preflight'
exit 0
