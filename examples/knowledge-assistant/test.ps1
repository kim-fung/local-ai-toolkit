#Requires -Version 7.0
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
$dir=Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
$id=[guid]::NewGuid().ToString('N')
$root=Join-Path $dir $id
if (Test-Path -LiteralPath $root) { throw 'Expected unused synthetic directory' }
$arguments=@('--smoke',$id)
if ($RunLocal) { $arguments+='--local' }
$start=[datetime]::UtcNow
try {
    $process=Start-Process "$dir/Assistant.exe" -ArgumentList $arguments -PassThru
    if (!$process.WaitForExit(210000)) { $process.Kill($true); $process.WaitForExit(); throw 'Smoke timeout' }
    if ($process.ExitCode -ne 0) { throw "Smoke failed ($($process.ExitCode)); inspect output failure.txt if present" }
    foreach ($name in 'empty','answer','narrow') {
        if ((Get-Item -LiteralPath "$dir/$name.png").LastWriteTimeUtc -lt $start) { throw 'Stale capture' }
    }
    "PASS WinUI synthetic libraries, import, refresh, refusal, exact span, cancellation and deletion; cached models: $RunLocal"
} finally {
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
