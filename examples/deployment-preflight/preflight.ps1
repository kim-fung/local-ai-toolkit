#requires -Version 7.0
param(
    [ValidateSet('compact', 'long-context')]
    [string]$Scenario = 'compact',
    [hashtable]$Plan = (Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/$Scenario.psd1")
)
$ErrorActionPreference = 'Stop'

# Fixed application requirements, independent of the proposed manifest.
$fileLimit = 768
$peakLimit = 2048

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
    if ($Plan.Target -isnot [string] -or $Plan.Target -cne 'win-x64' -or
        $Plan.Runtime -isnot [string] -or $Plan.Runtime -cne 'ReaderCPU-2') {
        'target: supply a win-x64 build for ReaderCPU-2 and retest model loading on that target.'
    }
    if ($Plan.FileMiB -isnot [int] -or $Plan.FileMiB -le 0 -or $Plan.FileMiB -gt $fileLimit) {
        "storage: check the artifact size; supply a positive whole number up to $fileLimit MiB."
    }
    if ($Plan.PeakMiB -isnot [int] -or $Plan.PeakMiB -le 0) {
        'memory: measure peak runtime memory in whole MiB under the intended workload.'
    } elseif ($Plan.PeakMiB -gt $peakLimit) {
        "memory: peak $($Plan.PeakMiB) MiB exceeds $peakLimit MiB. Reduce context or concurrency and remeasure."
    }
    if ($Plan.Fallback -isnot [string] -or $Plan.Fallback -cne 'manual') {
        'fallback: provide offline manual entry on load or inference failure and test it with the model absent.'
    }
}

$blockers = @(Get-Blockers)
if ($blockers.Count) {
    foreach ($reason in $blockers) { "BLOCKED: $reason" }
    exit 2
}
"CANDIDATE: $($Plan.Model) for offline testing only; file $($Plan.FileMiB) MiB; peak $($Plan.PeakMiB) MiB; manual fallback."
exit 0
