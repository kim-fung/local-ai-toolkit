#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
if (!$RunLocal) {Write-Output 'BLOCKED: opt-in required (-RunLocal)'; exit 2}
$denied=& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1"
if ($LASTEXITCODE -ne 2 -or $denied -notmatch 'opt-in required') {throw 'Expected opt-in block'}
& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -RunLocal -SelfTest
exit $LASTEXITCODE
