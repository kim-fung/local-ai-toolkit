#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal,[ValidateSet('Small','Medium','Hybrid')][string]$Model='Medium',[switch]$Conversation)
$ErrorActionPreference='Stop'
if (!$RunLocal) {'BLOCKED: opt-in required (-RunLocal); no cache inspected'; exit 2}
$mode=if ($Conversation) {'Conversation'} else {'Knowledge'}
& "$PSScriptRoot/../cached-qwen/run.ps1" -RunLocal -Model $Model -Mode $mode
exit $LASTEXITCODE
