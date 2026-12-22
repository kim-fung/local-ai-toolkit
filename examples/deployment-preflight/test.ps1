#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$preflight = "$PSScriptRoot/preflight.ps1"

function Check($arguments, $code, $expected, $scriptPath = $preflight) {
    $output = & $scriptPath @arguments
    $actual = $LASTEXITCODE
    $text = $output -join "`n"
    if ($actual -ne $code -or $text -notmatch $expected -or ($code -eq 2 -and $text -match '(?m)^(FLEET )?CANDIDATE')) {
        throw "Expected exit $code and $expected; got $actual and $text"
    }
}

Check @{ Scenario = 'long-context' } 2 '(?s)^BLOCKED: memory.*3072.*2048.*Scenario: long-context.*-Scenario compact'
Check @{} 0 '^CANDIDATE: SampleReader-1.*640.*1536.*manual.*Scenario: compact'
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
Reject Target 'win-x86' target
Reject Target 'win-arm64' graph
Reject AppReadAllowed 'true' permission
Reject Quantization 'int4' graph
Reject Opset '18' graph
Reject FreeMiB 767 update
Reject OfflineRollbackTested $false rollback
Reject OfflineRollbackTested 'true' rollback
Reject Assets 'reader.onnx' assets
Reject Assets @('reader.onnx', 1) assets
Reject Runtime 'ReaderGPU-2' target
Reject FileMiB 769 storage
Reject PeakMiB 2049 memory
Reject PeakMiB 0 memory
Reject PeakMiB '1024' memory
Reject Fallback 'cloud' fallback
Reject Fallback 'none' fallback

$plan = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/compact.psd1"
foreach ($path in $plan.Assets) {
    Reject Assets @($plan.Assets | Where-Object { $_ -ne $path }) assets
}
$plan.FileMiB = 768
$plan.PeakMiB = 2048
Check @{ Plan = $plan } 0 'CANDIDATE: .*768.*2048'
foreach ($key in @($plan.Keys)) {
    $partial = $plan.Clone()
    $partial.Remove($key)
    Check @{ Plan = $partial } 2 '^BLOCKED: .+'
}
$arm = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/arm64.psd1"
$arm.PeakMiB = 1536
Check @{ Plan = $arm } 0 '^CANDIDATE:'
$arm.PeakMiB++
Check @{ Plan = $arm } 2 '^BLOCKED: memory:.*1537.*1536'
$arm.PeakMiB = 1408
$arm.Assets = $plan.Assets
Check @{ Plan = $arm } 2 '^BLOCKED: assets:.*win-arm64/ReaderCPU-2.dll'

$fleet = "$PSScriptRoot/fleet.ps1"
Check @{} 0 '(?s)^win-x64: CANDIDATE:.*win-arm64: CANDIDATE:.*FLEET CANDIDATE:' $fleet
Check @{ Scenario = 'failed-update' } 2 '(?s)^win-x64: CANDIDATE:.*win-arm64: BLOCKED: graph:.*assets:.*reader.data.*update:.*768.*rollback:.*FLEET BLOCKED:' $fleet
$plans = @{ 'win-x64' = $plan }
Check @{ Plans = $plans } 2 'win-arm64: BLOCKED: target:' $fleet
$plans['win-arm64'] = $plan
Check @{ Plans = $plans } 2 'win-arm64: BLOCKED: target:' $fleet
$plans['win-arm64'] = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/arm64.psd1"
$plans['win-x86'] = $plan
Check @{ Plans = $plans } 2 'BLOCKED: target: fleet' $fleet
$plans['Keys'] = @('win-x64','win-arm64')
Check @{ Plans = $plans } 2 'BLOCKED: target: fleet' $fleet
$plans.Remove('Keys')
$plans.Remove('win-x86')
$plan.UseApproved = $false
Check @{ Plans = $plans } 2 '(?s)win-x64: BLOCKED: rights:.*win-arm64: CANDIDATE:.*FLEET BLOCKED:' $fleet
'PASS: synthetic deployment preflight'
exit 0
