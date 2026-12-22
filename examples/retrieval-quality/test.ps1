#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
$denied=& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1"
if ($LASTEXITCODE -ne 2 -or $denied -notmatch 'opt-in required') {throw 'Expected opt-in block'}
if (!$RunLocal) {Write-Output 'PASS: retrieval opt-in guard only; no compilation or cache access.'; exit 0}
& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -RunLocal -SelfTest
exit $LASTEXITCODE
