#Requires -Version 7.5
param([string]$Action,[guid]$Session)
$ErrorActionPreference='Stop'
if ($Action -ne 'SmokeHang') {throw 'Smoke fixture only'}
. "$PSScriptRoot/../pretrained/assets.ps1"
$lib=Resolve-AssetRoot "$env:TEMP/windows-local-ai/studio-$Session"
$null=[Console]::In.ReadToEnd()
# Simulate a worker blocked in a child that ignores both cancellation markers.
$child=Start-Process "$PSHOME/pwsh.exe" -NoNewWindow -PassThru -ArgumentList '-NoProfile -NonInteractive -Command Start-Sleep -Seconds 30'
[IO.File]::WriteAllText("$lib/images.lock",[string]$child.Id)
$child.WaitForExit()
