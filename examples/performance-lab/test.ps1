#requires -Version 7.0
$ErrorActionPreference = 'Stop'
$compare = "$PSScriptRoot/compare.ps1"
$file = Join-Path ([IO.Path]::GetTempPath()) ("fixture-$([guid]::NewGuid()).json")
function Check($condition, $description) {
    if (!$condition) { throw "Failed: $description" }
}
function Replay($rows, $code) {
    ConvertTo-Json -InputObject $rows -Compress | Set-Content -LiteralPath $file -Encoding utf8NoBOM
    $json = & $compare -Path $file
    Check ($LASTEXITCODE -eq $code) "expected exit $code"
    $report = $json | ConvertFrom-Json
    Check ($report.performanceClaim -eq 'withheld') 'claim guard'
    if ($code -eq 2) { Check ($report.gate -eq 'blocked') 'blocked report' }
    $report
}
function Reject($rows, $message) {
    try { Replay $rows 0 | Out-Null } catch {
        if ($_.Exception.Message -like "$message*") { return }
        throw
    }
    throw "Expected rejection: $message"
}
try {
    $rows = @(& "$PSScriptRoot/fixture.ps1")
    $demo = & $compare | ConvertFrom-Json
    Check ($LASTEXITCODE -eq 0 -and $demo.gate -eq 'synthetic-only') 'demo boundary'
    $result = Replay $rows 0
    Check ($result.groups.Count -eq 4 -and $result.source -eq 'synthetic') 'four groups'
    $cold,$warm,$otherCold,$otherWarm = $result.groups
    Check ($cold.medianMs -eq 3547.5 -and $null -eq $cold.requestsPerSecond) 'cold start'
    Check ($warm.medianTtftMs -eq 172.5 -and $warm.p95TtftMs -eq 215 -and $warm.p95Ms -eq 2745) 'tails'
    Check ($warm.decodeTokensPerSecond -eq 25 -and $otherWarm.decodeTokensPerSecond -eq 40) 'decode'
    Check ($otherWarm.requestsPerSecond -eq 0.8 -and $otherCold.peakMiB -eq 2900) 'rate and peak'

    $boundary = @(& "$PSScriptRoot/fixture.ps1")
    $boundary[0].ttftMs = 1.000d
    $boundary[0].lastTokenMs = 1.001d
    Replay $boundary 0 | Out-Null
    $boundary[0].lastTokenMs = 1.0009d
    Reject $boundary 'Invalid attempt file'

    $result = Replay $rows[0..75] 2
    Check ($result.reasons -contains 'fewer than 20 trials') 'small sample'
    $rows[0].trial = 'unmatched'
    $result = Replay $rows 2
    Check ($result.groups[0].missing -eq 1 -and $result.groups[3].missing -eq 1) 'trial mismatch despite equal counts'
    $rows[0].trial = 'note-0-r0'
    $rows[0].accepted = $false
    $result = Replay $rows 2
    Check ($result.groups[0].timed -eq 20 -and $result.groups[0].rejected -eq 1) 'fast wrong answer'
    $rows[1].fallback = $true
    $rows[1].peakMiB = 5000
    foreach ($r in $rows) {
        if ($r.phase -eq 'warm' -and $r.route -eq 'candidate') {
            $r.accepted = $false
            $r.status = 'error'
            $r.ttftMs = $r.lastTokenMs = $r.outputTokens = 0
        }
    }
    $rows[3].status = 'timeout'
    $rows[6].status = 'cancelled'
    $result = Replay $rows 2
    $fallback = $result.groups[2]
    $failed = $result.groups[3]
    Check ($fallback.timed -eq 19 -and $fallback.fallbacks -eq 1 -and $fallback.peakMiB -eq 5000) 'fallback isolation'
    Check ($failed.failures -eq 20 -and $failed.timeouts -eq 1 -and $failed.cancellations -eq 1) 'failure accounting'
    Check ($failed.timed -eq 0 -and $null -eq $failed.p95Ms -and $null -eq $failed.decodeTokensPerSecond) 'no successes'

    $rows = @(& "$PSScriptRoot/fixture.ps1")
    Reject ($rows + $rows[0]) 'Duplicate trial'
    foreach ($field in 'cohort','rubric','workload','source') {
        $old = $rows[0].$field
        $rows[0].$field = if ($field -eq 'source') { 'observed' } else { 'changed' }
        Reject $rows "Mixed $field"
        $rows[0].$field = $old
    }
    foreach ($entry in @{serial=$false; accepted='true'; outputTokens=2.5; ttftMs=99999; peakMiB=0; status='timeout'}.GetEnumerator()) {
        $old = $rows[0].($entry.Key)
        $rows[0].($entry.Key) = $entry.Value
        Reject $rows 'Invalid attempt file'
        $rows[0].($entry.Key) = $old
    }
    $rows[0].PSObject.Properties.Remove('fallback')
    Reject $rows 'Invalid attempt file'
} finally { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
'PASS: synthetic performance lab arithmetic, evidence boundaries and adverse cases'
exit 0
