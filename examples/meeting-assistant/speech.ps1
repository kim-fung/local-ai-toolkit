#Requires -Version 7.0
param([switch]$TranscribeSynthetic)
$ErrorActionPreference = 'Stop'
if (!$TranscribeSynthetic -or $args.Count) { throw 'Only -TranscribeSynthetic is accepted. No audio paths.' }
$cache = Join-Path $PSScriptRoot '.local'
if ((Get-Item -Force -LiteralPath $cache).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unsafe cache' }
function CheckAsset($name, $bytes, $digest) {
    $item = Get-Item -LiteralPath (Join-Path $cache $name)
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint -or $item.Length -ne $bytes -or
        (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash -ne $digest) { throw "Invalid asset: $name" }
    $item.FullName
}
$zip = CheckAsset whisper.zip 3832432 b1514ebc099765e39fa37eb780b92a140a94c86bb0b3b3d98226b38825979732
$model = CheckAsset tiny.bin 77704715 921e4cf8686fdd993dcd081a5da5b6c365bfde1162e72b08d75ac75289920b1f
$run = (New-Item -ItemType Directory -Path (Join-Path $cache ([guid]::NewGuid().ToString('N')))).FullName
try {
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($file in 'whisper-cli.exe','ggml.dll','ggml-base.dll','ggml-cpu.dll','whisper.dll') {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry("Release/$file"), "$run\$file")
        }
    } finally { $archive.Dispose() }
    Add-Type -AssemblyName System.Speech
    $speaker = [System.Speech.Synthesis.SpeechSynthesizer]::new()
    try {
        $speaker.SelectVoiceByHints('NotSet','NotSet',0,[cultureinfo]'en-US')
        $speaker.SetOutputToWaveFile("$run\sample.wav", [System.Speech.AudioFormat.SpeechAudioFormatInfo]::new(16000,'Sixteen','Mono'))
        $speaker.Speak('We agreed to open the library on Tuesday. I will send the schedule by Friday. Who will bring the books?')
    } finally { $speaker.Dispose() }
    $start = [Diagnostics.ProcessStartInfo]::new("$run\whisper-cli.exe")
    $start.WorkingDirectory = $run
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.Environment.Clear()
    $start.Environment['SystemRoot'] = $env:SystemRoot
    $start.Environment['PATH'] = "$env:SystemRoot\System32"
    foreach ($arg in '-ng','-m',$model,'-f','sample.wav','-l','en') { $start.ArgumentList.Add($arg) }
    $p = [Diagnostics.Process]::Start($start)
    try {
        $text = $p.StandardOutput.ReadToEndAsync()
        if (!$p.WaitForExit(45000)) { $p.Kill($true); throw 'Speech timed out' }
        if ($p.ExitCode) { throw 'Local transcription failed' }
        $lines = foreach ($line in ($text.Result -split '\r?\n')) {
            if ($line -match '^\[(\d\d:\d\d:\d\d)\.\d+ --> [\d:.]+\]\s*(\S.*)$') { "[$($Matches[1])] $($Matches[2])" }
        }
        if (!$lines) { throw 'Missing timestamped output' }
        [IO.File]::WriteAllLines("$run\speech.txt", [string[]]$lines)
        $destination = Join-Path $cache ("speech-{0}.txt" -f [guid]::NewGuid().ToString('N'))
        [IO.File]::Move("$run\speech.txt", $destination, $false)
        $destination
    } finally { $p.Dispose() }
} finally { Remove-Item -LiteralPath $run -Recurse -Force }
