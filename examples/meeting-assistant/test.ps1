#Requires -Version 7.0
param([switch]$Actual)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
foreach ($file in 'Meeting.exe','Microsoft.ui.xaml.dll','Microsoft.UI.Xaml.Controls.dll') {
    if (!(Test-Path -LiteralPath "$dir/$file" -PathType Leaf)) { throw "Missing build output: $file" }
}
$arguments = @('--smoke')
foreach ($guard in @({ & "$PSScriptRoot/speech.ps1" }, { & "$PSScriptRoot/speech.ps1" -TranscribeSynthetic extra.wav })) {
    $rejected = $false
    try { & $guard } catch { $rejected = $_.Exception.Message -like 'Only -TranscribeSynthetic*' }
    if (!$rejected) { throw 'Speech guard failed' }
}
if ($Actual) {
    & "$PSScriptRoot/speech.ps1" -TranscribeSynthetic
    $arguments += '--actual'
}
$start = [datetime]::UtcNow
$process = Start-Process "$dir/Meeting.exe" -ArgumentList $arguments -PassThru
if (!$process.WaitForExit(65000)) { $process.Kill(); throw 'UI smoke exceeded deadline' }
if ($process.ExitCode -ne 0 -or (Get-Item -LiteralPath "$dir/narrow.png").LastWriteTimeUtc -lt $start) {
    throw "UI smoke failed ($($process.ExitCode)). Check failure.txt in the output if present."
}
"PASS: transcript, search, edit, export, validation, recovery, narrow layout and speech guards. Whisper requested: $Actual"
