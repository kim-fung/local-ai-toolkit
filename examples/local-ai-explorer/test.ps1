#Requires -Version 7.0
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
$dir=Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
$arguments=@('--smoke')
if ($RunLocal) { $arguments+='--local' }
$start=[datetime]::UtcNow
$process=Start-Process "$dir/Explorer.exe" -ArgumentList $arguments -PassThru
if (!$process.WaitForExit($(if ($RunLocal) {390000} else {45000}))) {
    $process.Kill($true)
    throw 'Explorer smoke timed out'
}
if ($process.ExitCode -ne 0) { throw "Explorer smoke failed ($($process.ExitCode)). See failure.txt if present." }
$pages=@('home','knowledge','chat','vision','models','performance','settings','developer','developer-narrow')
$pages+='playground','playground-narrow','storage','snippet','recovery','recovery-narrow'
$pages+='performance-empty','performance-detail','performance-narrow'
$pages+='performance-save','performance-confirm','performance-inventory'
$pages+='home-narrow','vision-narrow','models-narrow','settings-narrow','knowledge-narrow','knowledge-confirm','chat-narrow','copy-denied'
$pages+='command-denied','session-confirm','session-confirm-narrow'
if ($RunLocal) { $pages+='classification' }
foreach ($page in $pages) {
    $image=Get-Item -LiteralPath "$dir/$page.png"
    if ($image.LastWriteTimeUtc -lt $start -or $image.Length -lt 1024) { throw "Missing capture: $page" }
}
"PASS: nine WinUI pages at two sizes, clear confirmations, separate text and path, simulated guide copy denial and retry, playground, storage previews, rules-only search starters, snippet previews and exports, synthetic collection, cross-boundary citations, deletion, cancellation, navigation during drafts, confirmed clearing after cancellation, recovery, worker cleanup and residual warning, history and manual mode. File checks, Qwen comparison, streaming and follow-up, MiniLM, MobileNet and ViT-GPT-2 requested: $RunLocal"
