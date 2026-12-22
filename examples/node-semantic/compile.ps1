#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal,[guid]$Session)
if (!$RunLocal -or !$Session -or !$IsWindows) { exit 2 }
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
. "$PSScriptRoot/../ort-runtime.ps1"
$work=Join-Path $env:TEMP "windows-local-ai/node-semantic-$Session"
Invoke-CachedRuntime -Work $work -Sources "$PSScriptRoot/Encoder.cs","$PSScriptRoot/../pretrained/Retrieval.cs" -AppArgs 'compiled'
