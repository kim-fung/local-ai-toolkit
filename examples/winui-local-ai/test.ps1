#Requires -Version 7.0
param([switch]$Semantic)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
foreach ($file in 'Desk.exe','Microsoft.ui.xaml.dll','Microsoft.UI.Xaml.Controls.dll') {
    if (!(Test-Path -LiteralPath "$dir/$file" -PathType Leaf)) { throw "Missing build output: $file" }
}
$arguments = @('--smoke')
if ($Semantic) { $arguments += '--semantic' }
$start = [datetime]::UtcNow
$process = Start-Process "$dir/Desk.exe" -ArgumentList $arguments -PassThru
if (!$process.WaitForExit(65000)) { $process.Kill(); throw 'UI smoke exceeded deadline' }
if ($process.ExitCode -ne 0 -or (Get-Item -LiteralPath "$dir/guide.png").LastWriteTimeUtc -lt $start) {
    throw "UI smoke failed ($($process.ExitCode)). Check failure.txt in the output if present."
}
"PASS: native notice lookup, empty, provider failure, retry, cancellation and stale response. MiniLM requested: $Semantic"
