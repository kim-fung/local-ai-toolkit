#requires -Version 7.0
param([string]$Path)
$ErrorActionPreference = 'Stop'
$helper = "$PSScriptRoot/../../plugins/windows-local-ai/skills/windows-local-ai-verify/scripts/measure-samples.ps1"

function Read-Attempts {
    if ($Path -notmatch '\A(?:[a-z]:[\\/]|/(?!/))[^:\r\n]*\.json\z' -or ![IO.Path]::IsPathFullyQualified($Path)) {
        throw 'Supply an absolute local JSON path.'
    }
    $stream = $doc = $null
    try {
        $stream = [IO.File]::OpenRead($Path)
        $doc = [System.Text.Json.JsonDocument]::Parse($stream)
        foreach ($item in $doc.RootElement.EnumerateArray()) {
            $row = @{}
            foreach ($field in $item.EnumerateObject()) {
                $v = $field.Value
                $value = switch -CaseSensitive ($field.Name) {
                    { $_ -cin 'source','cohort','workload','rubric','route','phase','trial','status' } {
                        $id = $v.GetString()
                        if ($id -cnotmatch '\A[a-z][a-z0-9-]{0,31}\z') { throw 'Invalid ID' }
                        $id; break
                    }
                    { $_ -cin 'serial','fallback','accepted' } { $v.GetBoolean(); break }
                    { $_ -cin 'ttftMs','lastTokenMs','ms','peakMiB','outputTokens' } {
                        $number = $v.GetDouble()
                        if (![double]::IsFinite($number) -or $number -lt 0 -or $number -gt 1e9) { throw 'Invalid number' }
                        $number; break
                    }
                    default { throw 'Unknown field' }
                }
                $row.Add($field.Name,$value)
            }
            if ($row.Count -ne 16 -or $row.source -cnotin 'synthetic','observed' -or
                $row.phase -cnotin 'cold','warm' -or $row.route -cnotin 'baseline','candidate' -or
                $row.status -cnotin 'ok','error','timeout','cancelled' -or $row.peakMiB -le 0 -or
                $row.ms -lt 0.001 -or !$row.serial) { throw 'Invalid attempt' }
            if ($row.status -eq 'ok') {
                if ($row.ttftMs -lt 0.001 -or $row.lastTokenMs -gt $row.ms -or
                    ($row.lastTokenMs - $row.ttftMs) -lt 0.001 -or $row.outputTokens -lt 2 -or
                    $row.outputTokens % 1) { throw 'Invalid stream' }
            } elseif ($row.accepted -or $row.ttftMs -or $row.lastTokenMs -or $row.outputTokens) {
                throw 'Invalid failure'
            }
            [pscustomobject]$row
        }
    } catch { throw 'Invalid attempt file. Check the schema and serial streaming requirements.' }
    finally {
        if ($null -ne $doc) { $doc.Dispose() }
        if ($null -ne $stream) { $stream.Dispose() }
    }
}

$rows = if ($PSBoundParameters.ContainsKey('Path')) { Read-Attempts } else { & "$PSScriptRoot/fixture.ps1" }
if (!$rows) { throw 'No attempts.' }
$first = @($rows)[0]
$groups = [ordered]@{}
foreach ($route in 'baseline','candidate') {
    foreach ($phase in 'cold','warm') { $groups["$route/$phase"] = @{} }
}
$trials = @{}
foreach ($r in $rows) {
    foreach ($key in 'source','cohort','workload','rubric') {
        if ($r.$key -cne $first.$key) { throw "Mixed $key. Split the file." }
    }
    $group = $groups["$($r.route)/$($r.phase)"]
    if ($group.ContainsKey($r.trial)) { throw 'Duplicate trial in route/phase.' }
    $group[$r.trial] = $r
    $trials[$r.trial] = $true
}

# Use the shipped calculator for both duration distributions. Only project
# completed, intended-route attempts; retain rejected answers in the timings.
$samples = @(foreach ($r in $rows) {
    if ($r.fallback -or $r.status -ne 'ok') { continue }
    foreach ($metric in 'ms','ttftMs') {
        @{ cohort=$r.cohort; route="$($r.route)-$($metric.ToLowerInvariant())"; phase=$r.phase; ms=$r.$metric; serial=$true }
    }
})
$stats = @{}
if ($samples.Count) {
    $temp = Join-Path ([IO.Path]::GetTempPath()) ("lab-$([guid]::NewGuid()).json")
    try {
        ConvertTo-Json -InputObject $samples -Compress | Set-Content -LiteralPath $temp -Encoding utf8NoBOM
        foreach ($s in (& $helper -Path $temp)) { $stats["$($s.route)/$($s.phase)"] = $s }
    } finally { Remove-Item -LiteralPath $temp -ErrorAction Stop }
}

$blocks = [Collections.Generic.List[string]]::new()
if ($trials.Count -lt 20) { $blocks.Add('fewer than 20 trials') }
$summary = foreach ($key in $groups.Keys) {
    $route,$phase = $key.Split('/')
    $attempts = @($groups[$key].Values | Sort-Object trial)
    $missing = $trials.Count - $attempts.Count
    $fallbacks = $failed = $timeouts = $cancelled = $rejected = $tokens = 0
    $duration = $peak = 0.0
    foreach ($r in $attempts) {
        $peak = [math]::Max($peak,[double]$r.peakMiB)
        if ($r.fallback) { $fallbacks++ }
        if ($r.status -ne 'ok') {
            $failed++
            if ($r.status -eq 'timeout') { $timeouts++ }
            if ($r.status -eq 'cancelled') { $cancelled++ }
            continue
        }
        if (!$r.accepted) { $rejected++ }
        if (!$r.fallback) {
            $tokens += $r.outputTokens - 1
            $duration += $r.lastTokenMs - $r.ttftMs
        }
    }
    if ($missing) { $blocks.Add("$key missing trials") }
    if ($failed) { $blocks.Add("$key failures") }
    if ($fallbacks) { $blocks.Add("$key fallback") }
    if ($rejected) { $blocks.Add("$key quality") }
    $elapsed = $stats["$route-ms/$phase"]
    $ttft = $stats["$route-ttftms/$phase"]
    [ordered]@{
        route=$route; phase=$phase; attempts=$attempts.Count; missing=$missing
        failures=$failed; timeouts=$timeouts; cancellations=$cancelled; fallbacks=$fallbacks
        accepted=$attempts.Count-$failed-$rejected; rejected=$rejected; timed=[int]$elapsed.countSamples
        peakMiB=if ($attempts.Count) { $peak }; medianMs=$elapsed.medianMs; p95Ms=$elapsed.p95Ms
        medianTtftMs=$ttft.medianMs; p95TtftMs=$ttft.p95Ms; requestsPerSecond=$elapsed.requestsPerSecond
        decodeTokensPerSecond=if ($duration) { 1000.0*$tokens/$duration }
    }
}
[ordered]@{
    source=$first.source; cohort=$first.cohort; workload=$first.workload; rubric=$first.rubric
    gate=if ($blocks.Count) { 'blocked' } elseif ($first.source -eq 'synthetic') { 'synthetic-only' } else { 'descriptive-only' }
    performanceClaim='withheld'; reasons=$blocks.ToArray(); groups=$summary
} | ConvertTo-Json -Depth 5
if ($blocks.Count) { exit 2 }
exit 0
