#Requires -Version 7.0
param([switch]$TranscribeSynthetic, [switch]$EvaluateSynthetic)
$ErrorActionPreference = 'Stop'
if ($TranscribeSynthetic.IsPresent -eq $EvaluateSynthetic.IsPresent -or $args.Count) {
    throw 'Only -TranscribeSynthetic or -EvaluateSynthetic is accepted. No audio paths.'
}
$corpus = [ordered]@{
    library = 'We agreed to open the library on Tuesday. I will send the schedule by Friday. Who will bring the books?'
    negation = 'Do not close the gate. We have not approved the change.'
    names = 'Priya Shah will meet Luis Chen near Cedar Square.'
    counts = 'Send twelve blue folders and twenty three green labels to room nine.'
    correction = 'Is the review on Monday? No, move it to Wednesday afternoon.'
}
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
function Invoke-SyntheticClip([string]$reference) {
    $speaker = [System.Speech.Synthesis.SpeechSynthesizer]::new()
    try {
        $speaker.SelectVoiceByHints('NotSet','NotSet',0,[cultureinfo]'en-US')
        $speaker.SetOutputToWaveFile("$run\sample.wav", [System.Speech.AudioFormat.SpeechAudioFormatInfo]::new(16000,'Sixteen','Mono'))
        $voice = $speaker.Voice.Name
        $speaker.Speak($reference)
    } finally { $speaker.Dispose() }
    $start = [Diagnostics.ProcessStartInfo]::new("$run\whisper-cli.exe")
    $start.WorkingDirectory = $run
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.Environment.Clear()
    $start.Environment['SystemRoot'] = $env:SystemRoot
    $start.Environment['PATH'] = "$env:SystemRoot\System32"
    foreach ($arg in '-ng','-m',$model,'-f','sample.wav','-l','en') { $start.ArgumentList.Add($arg) }
    $p = [Diagnostics.Process]::Start($start)
    try {
        $text = $p.StandardOutput.ReadToEndAsync()
        $diagnostics = $p.StandardError.ReadToEndAsync()
        if (!$p.WaitForExit(45000)) { $p.Kill($true); $p.WaitForExit(); throw 'Speech timed out' }
        if ($p.ExitCode) { throw 'Local transcription failed' }
        $previous = ''
        $lines = foreach ($line in ($text.Result -split '\r?\n')) {
            if (!$line.Trim()) { continue }
            if ($line -notmatch '^\[([0-9]{2}:[0-5][0-9]:[0-5][0-9])\.([0-9]{3}) --> ([0-9]{2}:[0-5][0-9]:[0-5][0-9]\.[0-9]{3})\]\s*(\S.*)$') {
                throw 'Malformed timestamped output'
            }
            $stamp = "$($Matches[1]).$($Matches[2])"
            if ($stamp -lt $previous -or $stamp -gt $Matches[3]) { throw 'Invalid segment order' }
            $previous = $stamp
            "[$($Matches[1])] $($Matches[4])"
        }
        if (!$lines) { throw 'Missing timestamped output' }
        [pscustomobject]@{ Voice = $voice; Lines = [string[]]$lines }
    } finally { $p.Dispose() }
}
$run = (New-Item -ItemType Directory -Path (Join-Path $cache ([guid]::NewGuid().ToString('N')))).FullName
try {
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($file in 'whisper-cli.exe','ggml.dll','ggml-base.dll','ggml-cpu.dll','whisper.dll') {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry("Release/$file"), "$run\$file")
        }
    } finally { $archive.Dispose() }
    Add-Type -AssemblyName System.Speech
    if ($EvaluateSynthetic) {
        $results = foreach ($id in $corpus.Keys) {
            $clip = Invoke-SyntheticClip $corpus[$id]
            Remove-Item -LiteralPath "$run\sample.wav"
            [pscustomobject]@{
                Id = $id; Voice = $clip.Voice; Reference = $corpus[$id]
                Transcript = ($clip.Lines -replace '^\[[0-9:]{8}\] ', '') -join ' '
            }
        }
        $results
    } else {
        $clip = Invoke-SyntheticClip $corpus.library
        [IO.File]::WriteAllLines("$run\speech.txt", $clip.Lines)
        $destination = Join-Path $cache ("speech-{0}.txt" -f [guid]::NewGuid().ToString('N'))
        [IO.File]::Move("$run\speech.txt", $destination, $false)
        $destination
    }
} finally { Remove-Item -LiteralPath $run -Recurse -Force }
