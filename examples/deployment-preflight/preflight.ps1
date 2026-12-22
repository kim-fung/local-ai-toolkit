#requires -Version 7.0
param(
    [ValidateSet('compact', 'long-context', 'arm64')]
    [string]$Scenario = 'compact',
    [hashtable]$Plan = (Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/$Scenario.psd1")
)
$ErrorActionPreference = 'Stop'

# Fixed application requirements, independent of the proposed manifest.
$fileLimit = 768
$scratchMiB = 128
$profiles = @{
    'win-x64'   = @{ PeakMiB = 2048; Opsets = @(17, 18) }
    'win-arm64' = @{ PeakMiB = 1536; Opsets = @(17) }
}

function Get-Blockers {
    if ($Plan.Model -isnot [string] -or $Plan.Model -cne 'SampleReader-1') {
        'model: pin the reviewed SampleReader-1 revision or repeat the review for a new model.'
    }
    if ($Plan.UseApproved -isnot [bool] -or !$Plan.UseApproved -or
        $Plan.RedistributionApproved -isnot [bool] -or !$Plan.RedistributionApproved) {
        'rights: obtain approval for both intended use and redistribution before bundling.'
    }
    if ($Plan.Delivery -isnot [string] -or $Plan.Delivery -cne 'bundled' -or
        $Plan.RequiresNetwork -isnot [bool] -or $Plan.RequiresNetwork) {
        'network: bundle all dependencies and verify offline setup, first launch and inference.'
    }
    if ($Plan.AppReadAllowed -isnot [bool] -or !$Plan.AppReadAllowed) {
        'permission: verify read access to the complete bundle under the normal app identity.'
    }
    $required = @('reader.onnx', 'reader.data', 'tokenizer.json', 'config.json', 'NOTICE')
    $limits = $null
    if ($Plan.Target -is [string] -and $Plan.Target -cin $profiles.Keys) {
        $limits = $profiles[$Plan.Target]
        $required += "$($Plan.Target)/ReaderCPU-2.dll"
        if ($Plan.Opset -isnot [int] -or $Plan.Opset -notin $limits.Opsets -or
            $Plan.Quantization -isnot [string] -or $Plan.Quantization -cne 'int8-qdq') {
            "graph: require int8-qdq and a reviewed opset ($($limits.Opsets -join ', ')) for $($Plan.Target)."
        }
    } else {
        'target: select a reviewed win-x64 or win-arm64 package.'
    }
    if ($Plan.Runtime -isnot [string] -or $Plan.Runtime -cne 'ReaderCPU-2') {
        'target: supply ReaderCPU-2 and retest model loading on that target.'
    }
    if ($Plan.Assets -isnot [array] -or @($Plan.Assets | Where-Object { $_ -isnot [string] }).Count) {
        'assets: declare an array of packaged paths.'
    } else {
        foreach ($path in $required) {
            if ($path -cnotin $Plan.Assets) { "assets: bundle missing $path." }
        }
    }
    if ($Plan.FileMiB -isnot [int] -or $Plan.FileMiB -le 0 -or $Plan.FileMiB -gt $fileLimit) {
        "storage: check the artifact size; supply a positive whole number up to $fileLimit MiB."
    } elseif ($Plan.FreeMiB -isnot [int] -or $Plan.FreeMiB -lt ($Plan.FileMiB + $scratchMiB)) {
        "update: reserve $($Plan.FileMiB + $scratchMiB) MiB free to stage the new bundle alongside the installed version."
    }
    if ($Plan.OfflineRollbackTested -isnot [bool] -or !$Plan.OfflineRollbackTested) {
        'rollback: rehearse restoring the previous complete bundle offline after a failed update.'
    }
    if ($Plan.PeakMiB -isnot [int] -or $Plan.PeakMiB -le 0) {
        'memory: measure peak runtime memory in whole MiB under the intended workload.'
    } elseif ($limits -and $Plan.PeakMiB -gt $limits.PeakMiB) {
        $peakLimit = $limits.PeakMiB
        "memory: peak $($Plan.PeakMiB) MiB exceeds $peakLimit MiB. Reduce context or concurrency and remeasure."
    }
    if ($Plan.Fallback -isnot [string] -or $Plan.Fallback -cne 'manual') {
        'fallback: provide offline manual entry on load or inference failure and test it with the model absent.'
    }
}

$blockers = @(Get-Blockers)
$label = if ($PSBoundParameters.ContainsKey('Plan')) { 'custom' } else { $Scenario }
if ($blockers.Count) {
    foreach ($reason in $blockers) { "BLOCKED: $reason Scenario: $label." }
    if ($label -eq 'long-context') { 'Retry with -Scenario compact (expected exit 0 for the smaller synthetic workload).' }
    exit 2
}
"CANDIDATE: $($Plan.Model) for offline testing only; file $($Plan.FileMiB) MiB; peak $($Plan.PeakMiB) MiB; manual fallback. Scenario: $label."
exit 0
