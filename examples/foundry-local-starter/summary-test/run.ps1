#Requires -Version 7.4
# Runs the built starter on made-up notes and applies simple text checks. A pass is a hint, not proof: read the summaries.
param(
    [Parameter(Mandatory)][string]$App,
    [Parameter(Mandatory)][string]$Model,
    [string]$Cache,
    [string]$Report
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$App = (Resolve-Path -LiteralPath $App).Path
if ($Report -and (Test-Path -LiteralPath $Report)) { throw 'Report already exists. Choose another name.' }
$notes = Get-Content -LiteralPath "$PSScriptRoot/notes.json" -Raw | ConvertFrom-Json
$work = [IO.Directory]::CreateTempSubdirectory('foundry-eval-').FullName
$options = @('--model', $Model)
if ($Cache) { $options += '--cache', $Cache }
try {
    $results = foreach ($note in $notes) {
        $file = Join-Path $work "$($note.id).txt"
        [IO.File]::WriteAllText($file, $note.text)
        $timer = [Diagnostics.Stopwatch]::StartNew()
        $summary = (& $App summarize $file @options 2>$null) -join ' '
        $code = $LASTEXITCODE
        $seconds = [math]::Round($timer.Elapsed.TotalSeconds, 1)
        if ($code -in 2, 3, 130) { throw "Starter stopped with exit $code. Check the model ID and cache." }
        $missing = @($note.must | Where-Object { $summary -notmatch $_ })
        $forbidden = @($note.mustNot | Where-Object { $summary -match $_ })
        $status = if ($code) { 'none' } elseif ($missing.Count -or $forbidden.Count) { 'check' } else { 'pass' }
        Write-Host "$status  $($note.id)  $seconds s"
        [pscustomobject]@{ id=$note.id; status=$status; seconds=$seconds; text=$note.text; summary=$summary; missing=$missing; forbidden=$forbidden }
    }
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
"$Model`: $(@($results | Where-Object status -eq 'pass').Count) of $($results.Count) passed the text checks. Read every summary before trusting this."
if ($Report) { [IO.File]::WriteAllText([IO.Path]::GetFullPath($Report, $PWD.Path), (ConvertTo-Json -InputObject @($results) -Depth 4)) }
