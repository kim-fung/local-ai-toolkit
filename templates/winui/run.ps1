#Requires -Version 7.0
param([switch]$Smoke, [switch]$RunLocal)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
foreach ($file in 'Desk.exe','Microsoft.ui.xaml.dll','Microsoft.UI.Xaml.Controls.dll','capability.txt') {
    if (!(Test-Path -LiteralPath "$dir/$file" -PathType Leaf)) { throw "Missing $file. Run build.ps1 -Feed ABSOLUTE_PATH first." }
}
$options = @{ FilePath = "$dir/Desk.exe"; PassThru = $true; WorkingDirectory = $dir }
if ($Smoke) {
    $options.ArgumentList = '--smoke'
} elseif ($RunLocal) {
    if ([IO.File]::ReadAllText("$dir/capability.txt").Trim() -eq 'search') {
        'Local inference unavailable for search. Run ./run.ps1 without -RunLocal.'
        exit 2
    }
    if ($env:WINAI_MODEL -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9._-]*:[a-zA-Z0-9][a-zA-Z0-9._-]*\z' -or
        $env:WINAI_MODEL -match 'cloud|remote') {
        throw 'Set WINAI_MODEL to a trusted installed local Ollama name:tag without cloud or remote markers.'
    }
    $options.ArgumentList = '--local'
}
$start = [datetime]::UtcNow
$process = Start-Process @options
if (!$Smoke) { return }
if (!$process.WaitForExit(45000)) { $process.Kill(); throw 'Window smoke timed out' }
if ($process.ExitCode -ne 0 -or (Get-Item -LiteralPath "$dir/smoke.png").LastWriteTimeUtc -lt $start) {
    throw "Smoke failed ($($process.ExitCode)). Check failure.txt in the output if present."
}
"PASS: native WinUI $((Get-Content -LiteralPath "$dir/capability.txt" -Raw).Trim()) window, sample results, cancellation and recovery (no model call)"
