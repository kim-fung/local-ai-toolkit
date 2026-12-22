#Requires -Version 7.0
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
$dir=Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
$arguments=@('--smoke')
if ($RunLocal) { $arguments+='--local' }
$start=[datetime]::UtcNow
$process=Start-Process "$dir/Explorer.exe" -ArgumentList $arguments -PassThru
if (!$process.WaitForExit($(if ($RunLocal) {330000} else {45000}))) {
    $process.Kill($true)
    throw 'Explorer smoke timed out'
}
if ($process.ExitCode -ne 0) { throw "Explorer smoke failed ($($process.ExitCode)). See failure.txt if present." }
foreach ($page in 'home','knowledge','chat','vision','models','performance','settings') {
    $image=Get-Item -LiteralPath "$dir/$page.png"
    if ($image.LastWriteTimeUtc -lt $start -or $image.Length -lt 1024) { throw "Missing capture: $page" }
}
"PASS: seven WinUI pages, synthetic file and text, citations, deletion, cancellation, failure recovery, history and manual mode. Qwen, MiniLM, MobileNet and ViT-GPT-2 requested: $RunLocal"
