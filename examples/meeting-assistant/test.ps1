#Requires -Version 7.0
param([switch]$Actual, [switch]$SpeechOnly, [switch]$ParserOnly)
$ErrorActionPreference = 'Stop'
if ($args.Count -or $PSBoundParameters.Count -gt 1) { throw 'Choose -ParserOnly, -SpeechOnly or -Actual, without paths.' }
. "$PSScriptRoot/segments.ps1"
$sample='[00:00:01.999 --> 00:00:02.001] One'
$parsed=ConvertFrom-SpeechSegments "$sample`r`n$sample`n[00:00:02.050 --> 00:00:03.000] Two`n"
if (($parsed -join '|') -cne '[00:00:01] One|[00:00:01] One|[00:00:02] Two') { throw 'Segment truncation or ordering changed' }
foreach ($bad in '', '  ', 'no timestamp', '[00:60:00.000 --> 00:61:00.000] Bad',
    '[00:00:01.001 --> 00:00:01.000] Reversed', "$sample`n[00:00:01.998 --> 00:00:02.000] Earlier", "$sample`ninvalid") {
    $emitted=$false
    try { ConvertFrom-SpeechSegments $bad | ForEach-Object { $emitted=$true }; throw 'Accepted malformed response' }
    catch {
        if ($emitted -or $_.Exception.Message -cnotin 'Missing timestamped output','Malformed timestamped output','Invalid segment order') { throw }
    }
}
if ($ParserOnly) { 'PASS: speech segment order, repeated stamps, truncation and malformed response rejection'; return }

function Get-Words([string]$text) {
    $text.ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_ }
}

function Measure-Words([string]$reference, [string]$transcript) {
    $expected = @(Get-Words $reference)
    $heard = @(Get-Words $transcript)
    if (!$expected.Count -or !$heard.Count) { throw 'Empty normalized text' }
    # Word Levenshtein distance: previous and current prefix rows.
    $prev = 0..$heard.Count
    for ($i = 1; $i -le $expected.Count; $i++) {
        $row = [int[]]::new($heard.Count + 1)
        $row[0] = $i
        for ($j = 1; $j -le $heard.Count; $j++) {
            $cost = [int]($expected[$i-1] -cne $heard[$j-1])
            $row[$j] = [math]::Min($prev[$j-1] + $cost, 1 + [math]::Min($prev[$j], $row[$j-1]))
        }
        $prev = $row
    }
    [pscustomobject]@{ Errors = $prev[-1]; Words = $expected.Count }
}

foreach ($guard in @(
    { & "$PSScriptRoot/speech.ps1" },
    { & "$PSScriptRoot/speech.ps1" -TranscribeSynthetic extra.wav },
    { & "$PSScriptRoot/speech.ps1" -EvaluateSynthetic extra.wav },
    { & "$PSScriptRoot/speech.ps1" -EvaluateSynthetic -TranscribeSynthetic }
)) {
    $rejected = $false
    try { & $guard } catch { $rejected = $_.Exception.Message -like 'Only -TranscribeSynthetic*' }
    if (!$rejected) { throw 'Speech guard failed' }
}
if ($SpeechOnly) {
    foreach ($case in @(
        @('ONE, two!', 'one-two', 0), @('one two', 'one', 1), @('one two', 'one three', 1),
        @('one two', 'one more two', 1), @('one two', '1 2 three', 3), @('a b a', 'b a b', 2)
    )) {
        if ((Measure-Words $case[0] $case[1]).Errors -ne $case[2]) { throw 'Word distance check failed' }
    }
    foreach ($case in @(@('!', 'one'), @('one', '...'))) {
        try { Measure-Words $case[0] $case[1]; throw 'Accepted empty text' }
        catch { if ($_.Exception.Message -ne 'Empty normalized text') { throw } }
    }

    # Keep destructive fixture tests and retained transcripts away from the real assets.
    $source = Join-Path $PSScriptRoot '.local'
    foreach ($item in $source, "$source/whisper.zip", "$source/tiny.bin") {
        if ((Get-Item -Force -LiteralPath $item).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unsafe cache' }
    }
    $root = (New-Item -ItemType Directory -Path (Join-Path $source ([guid]::NewGuid()))).FullName
    try {
        $cache = (New-Item -ItemType Directory -Path "$root/.local").FullName
        $scriptPath = Join-Path $root 'speech.ps1'
        Copy-Item -LiteralPath "$PSScriptRoot/speech.ps1" -Destination $scriptPath
        Copy-Item -LiteralPath "$PSScriptRoot/segments.ps1" -Destination $root
        [IO.File]::WriteAllBytes("$cache/whisper.zip", [byte[]]::new(3832432))
        try { & $scriptPath -EvaluateSynthetic; throw 'Accepted wrong runtime digest' }
        catch { if ($_.Exception.Message -ne 'Invalid asset: whisper.zip') { throw } }
        Copy-Item -LiteralPath "$source/whisper.zip" -Destination $cache -Force
        [IO.File]::WriteAllText("$cache/tiny.bin", 'truncated')
        try { & $scriptPath -TranscribeSynthetic; throw 'Accepted truncated model' }
        catch { if ($_.Exception.Message -ne 'Invalid asset: tiny.bin') { throw } }
        if (@(Get-ChildItem -Force -LiteralPath $cache).Count -ne 2) { throw 'Failed run left files' }
        Copy-Item -LiteralPath "$source/tiny.bin" -Destination $cache -Force
        $first = & $scriptPath -TranscribeSynthetic
        $before = (Get-FileHash -LiteralPath $first).Hash
        Remove-Item -LiteralPath "$cache/tiny.bin"
        try { & $scriptPath -EvaluateSynthetic; throw 'Accepted missing model' }
        catch [System.Management.Automation.ItemNotFoundException] {
            if ($_.TargetObject -notlike '*tiny.bin') { throw }
        }
        if ((Get-FileHash -LiteralPath $first).Hash -ne $before -or
            @(Get-ChildItem -Force -LiteralPath $cache).Count -ne 2) { throw 'Missing model changed prior results' }
        Copy-Item -LiteralPath "$source/tiny.bin" -Destination $cache
        $second = & $scriptPath -TranscribeSynthetic
        $clips = @(& $scriptPath -EvaluateSynthetic)
        if (($clips.Id -join ',') -cne 'library,negation,names,counts,correction') { throw 'Unexpected corpus' }
        if ($first -eq $second -or (Get-FileHash -LiteralPath $first).Hash -ne $before -or
            @(Get-ChildItem -Force -LiteralPath $cache).Count -ne 4) { throw 'Unexpected cache retention' }
        foreach ($path in $first, $second) {
            if ([IO.Path]::GetDirectoryName($path) -ne $cache -or [IO.Path]::GetFileName($path) -cnotmatch '^speech-[a-f0-9]{32}\.txt$' -or
                (Get-Content -LiteralPath $path -Raw) -notmatch '^\[[0-9:]{8}\] \S') { throw 'Invalid retained transcript' }
        }
        $errors = $words = 0
        foreach ($clip in $clips) {
            $score = Measure-Words $clip.Reference $clip.Transcript
            $errors += $score.Errors
            $words += $score.Words
            '{0} ({1}): {2}/{3} WER {4:F2}% | {5}' -f $clip.Id,$clip.Voice,$score.Errors,$score.Words,(100*$score.Errors/$score.Words),$clip.Transcript
        }
        'Corpus: {0}/{1} WER {2:F2}%' -f $errors,$words,(100*$errors/$words)
    } finally { Remove-Item -LiteralPath $root -Recurse -Force }
    'PASS: speech guards, scoring, asset rejection, recovery and retention (no accuracy threshold).'
    return
}
$dir = Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
foreach ($file in 'Meeting.exe','Microsoft.ui.xaml.dll','Microsoft.UI.Xaml.Controls.dll') {
    if (!(Test-Path -LiteralPath "$dir/$file" -PathType Leaf)) { throw "Missing build output: $file" }
}
$arguments = @('--smoke')
if ($Actual) {
    $cache = Join-Path $PSScriptRoot '.local'
    $previous = $null
    foreach ($attempt in 1..2) {
        $path = & "$PSScriptRoot/speech.ps1" -TranscribeSynthetic
        $name = [IO.Path]::GetFileName($path)
        if ($name -cnotmatch '^speech-[a-f0-9]{32}\.txt$' -or [IO.Path]::GetDirectoryName($path) -ne $cache -or
            !(Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Unexpected transcript path' }
        if ($previous -and ($path -eq $previous -or (Get-FileHash -LiteralPath $previous).Hash -ne $hash)) {
            throw 'Previous transcript not preserved'
        }
        $previous = $path
        $hash = (Get-FileHash -LiteralPath $path).Hash
        "Created $path"
    }
    $arguments += '--actual', $name
}
$start = [datetime]::UtcNow
$process = Start-Process "$dir/Meeting.exe" -ArgumentList $arguments -PassThru
if (!$process.WaitForExit(65000)) { $process.Kill(); throw 'UI smoke exceeded deadline' }
if ($process.ExitCode -ne 0 -or (Get-Item -LiteralPath "$dir/narrow.png").LastWriteTimeUtc -lt $start) {
    throw "UI smoke failed ($($process.ExitCode)). Check failure.txt in the output if present."
}
"PASS: transcript, search, edit, export, validation, recovery, narrow layout and speech guards. Whisper requested: $Actual"
