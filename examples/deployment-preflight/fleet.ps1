#requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'Example')]
param(
    [Parameter(ParameterSetName = 'Example')]
    [ValidateSet('ready', 'failed-update')]
    [string]$Scenario = 'ready',
    [Parameter(Mandatory, ParameterSetName = 'Custom')]
    [hashtable]$Plans
)
$ErrorActionPreference = 'Stop'

if ($PSCmdlet.ParameterSetName -eq 'Example') {
    $Plans = @{
        'win-x64' = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/compact.psd1"
        'win-arm64' = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/arm64.psd1"
    }
    if ($Scenario -eq 'failed-update') {
        $arm = $Plans['win-arm64']
        $arm.Assets = @($arm.Assets | Where-Object { $_ -ne 'reader.data' })
        $arm.Opset = 18
        $arm.FreeMiB = 700
        $arm.OfflineRollbackTested = $false
    }
}

$blocked = $false
$targets = @('win-x64', 'win-arm64')
foreach ($key in $Plans.psbase.Keys) {
    if ($key -isnot [string] -or $key -cnotin $targets) {
        'BLOCKED: target: fleet includes an unreviewed architecture.'
        $blocked = $true
    }
}
foreach ($target in $targets) {
    $plan = $Plans[$target]
    if ($plan -isnot [hashtable] -or $plan.Target -isnot [string] -or $plan.Target -cne $target) {
        "${target}: BLOCKED: target: missing or mismatched package."
        $blocked = $true
        continue
    }
    $result = & "$PSScriptRoot/preflight.ps1" -Plan $plan
    if ($LASTEXITCODE -ne 0) { $blocked = $true }
    foreach ($line in $result) { "${target}: $line" }
}
if ($blocked) {
    'FLEET BLOCKED: resolve every target failure.'
    exit 2
}
'FLEET CANDIDATE: both packages ready for offline testing only.'
exit 0
