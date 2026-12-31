#Requires -Version 7.4
# Summarizes notes with each model and applies simple text checks. A pass is a hint, not proof: read the summaries.
# Totals and note numbers only, unless -ShowText adds the names, notes and summaries.
param(
    [Parameter(Mandatory)][string]$App,
    [Parameter(Mandatory)][string[]]$Model,
    [string]$Cache,
    [string]$Hardware,
    [string]$Notes = "$PSScriptRoot/notes.json",
    [string]$Report,
    [switch]$ShowText
)
$ErrorActionPreference = 'Stop'
$App = (Resolve-Path -LiteralPath $App).Path
if ($Report) {
    $Report = [IO.Path]::GetFullPath($Report, $PWD.Path)
    if (Test-Path -LiteralPath $Report) { throw 'Report already exists. Choose another name.' }
}
$items = if (Test-Path -LiteralPath $Notes -PathType Container) {
    Get-ChildItem -LiteralPath $Notes -File -Filter *.txt | Sort-Object Name | ForEach-Object {
        [pscustomobject]@{ id=$_.BaseName; text=[IO.File]::ReadAllText($_.FullName); must=@(); mustNot=@() }
    }
} else { Get-Content -LiteralPath $Notes -Raw | ConvertFrom-Json }
$items = @($items)
if (!$items.Count) { throw 'No notes found. Use a folder of .txt files or a file like notes.json.' }

function Invoke-App([string[]]$Tokens) {
    $start = [Diagnostics.ProcessStartInfo]::new($App)
    $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    foreach ($token in $Tokens) { $start.ArgumentList.Add($token) }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $process = [Diagnostics.Process]::Start($start)
    try {
        $out = $process.StandardOutput.ReadToEndAsync()
        $errors = $process.StandardError.ReadToEndAsync()
        $peak = 0L
        while (!$process.WaitForExit(100)) {
            try { $process.Refresh(); $peak = [math]::Max($peak, $process.PeakWorkingSet64) } catch { }
            if ($timer.Elapsed.TotalMinutes -gt 10) { throw 'The app did not finish within 10 minutes.' }
        }
        [pscustomobject]@{ code=$process.ExitCode; text=$out.Result.Trim(); errors=$errors.Result.Trim(); seconds=[math]::Round($timer.Elapsed.TotalSeconds, 1); peakMB=[math]::Round($peak / 1MB) }
    } finally {
        if (!$process.HasExited) { $process.Kill($true) }
        $process.Dispose()
    }
}

$work = [IO.Directory]::CreateTempSubdirectory('foundry-notes-').FullName
try {
    $results = foreach ($id in $Model) {
        $number = 0
        foreach ($note in $items) {
            $file = Join-Path $work "$(($number++)).txt"
            $name = if ($ShowText) { $note.id } else { "note $number" }
            [IO.File]::WriteAllText($file, $note.text)
            $tokens = @('summarize', $file, '--model', $id)
            if ($Cache) { $tokens += '--cache', $Cache }
            if ($Hardware) { $tokens += '--hardware', $Hardware }
            $run = Invoke-App $tokens
            # Exit 4 with this message means the model gave no complete summary. Anything else is a setup problem, not a result.
            if ($run.code -and !($run.code -eq 4 -and $run.errors -match 'No complete summary' -and $run.errors -notmatch 'The server used ')) { throw "The app stopped with exit $($run.code) on '$name'. Check the model ID, --cache, --hardware and note length.`n$($run.errors)" }
            $summary = $run.text
            $missing = @($note.must | Where-Object { $_ -and $summary -notmatch $_ })
            $forbidden = @($note.mustNot | Where-Object { $_ -and $summary -match $_ })
            $status = if ($run.code) { 'none' } elseif ($missing.Count -or $forbidden.Count) { 'check' } elseif (!@($note.must).Count -and !@($note.mustNot).Count) { 'read' } else { 'pass' }
            Write-Host "$status  $name  $($run.seconds) s"
            $row = [ordered]@{ model=$id; requestedHardware=$Hardware; note=$name; status=$status; seconds=$run.seconds; peakMB=$run.peakMB; characters=$note.text.Length; summaryCharacters=$summary.Length }
            if ($ShowText) { $row.text = $note.text; $row.summary = $summary; $row.missing = $missing; $row.forbidden = $forbidden }
            [pscustomobject]$row
        }
    }
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
foreach ($group in $results | Group-Object model) {
    $rows = $group.Group
    $times = @($rows.seconds | Sort-Object)
    $checked = @($items | Where-Object { @($_.must).Count + @($_.mustNot).Count }).Count
    $score = if ($checked) { "$(@($rows | Where-Object status -eq 'pass').Count) of $checked passed the text checks" } else { "$($rows.Count) note(s) summarized, with no text checks to apply" }
    "$($group.Name): $score, $(@($rows | Where-Object status -eq 'none').Count) gave no summary. Middle time $($times[[math]::Floor($times.Count / 2)]) s per note including loading. The app used up to $(($rows.peakMB | Measure-Object -Maximum).Maximum) MB of memory$(if (Test-Path -LiteralPath (Join-Path (Split-Path (Split-Path $App)) 'LocalServer.cs')) { ', which leaves out Ollama or LM Studio' })."
}
"The checks cannot tell whether a summary is right.$(if (!$ShowText) { ' Repeat with --show-text to read every one before choosing a model.' })"
if ($Report) { [IO.File]::WriteAllText($Report, (ConvertTo-Json -InputObject @($results) -Depth 4)); "Report: $Report$(if ($ShowText) { '. It holds your notes and the summaries.' } else { '. It has no note text or file names.' })" }
elseif ($ShowText) { foreach ($row in $results) { "`n[$($row.status)] $($row.note), $($row.model)`n  Note:    $($row.text)`n  Summary: $($row.summary)" } }
