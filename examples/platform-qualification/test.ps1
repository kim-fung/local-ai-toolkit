#requires -Version 7.4
[CmdletBinding(PositionalBinding=$false)]
param([switch]$Inspect)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/score.ps1"
$runner = "$PSScriptRoot/preflight.ps1"
$message = & $runner
if ($LASTEXITCODE -ne 2 -or $message -notmatch 'opt-in required') { throw 'Missing inspection guard' }

function Expect-Rejection([scriptblock]$Change) {
    $copy = $json | ConvertFrom-Json -AsHashtable
    & $Change $copy
    try { Assert-PlatformReport $copy } catch { return }
    throw 'Accepted invalid report'
}

$facts = @{}
foreach ($id in $criteria.Keys) {
    $facts[$id] = @{}
    foreach ($name in $criteria[$id]) { $facts[$id][$name] = $false }
}
if ((Measure-PlatformEvidence $facts).pairsObserved -ne 0) { throw 'Empty evidence credited' }
$count = 0
foreach ($id in $criteria.Keys) {
    $first,$second = $criteria[$id]
    $facts[$id][$first] = $true
    if ((Measure-PlatformEvidence $facts).pairsObserved -ne $count) { throw 'Half pair credited' }
    $facts[$id][$second] = $true
    $count++
    $report = Measure-PlatformEvidence $facts
    if ($report.pairsObserved -ne $count -or ($report.rows.decision -cne 'hold')) { throw 'Score or hold changed' }
}
if ($count -ne 10) { throw 'Target count changed' }
$json = $report | ConvertTo-Json -Depth 5
Assert-PlatformReport ($json | ConvertFrom-Json -AsHashtable)
Expect-Rejection { param($r) $r.rows[0].decision = 'pass' }
Expect-Rejection { param($r) $r.rows[0].target = 'unknown' }
Expect-Rejection { param($r) $r.rows[1] = $r.rows[0] }
Expect-Rejection { param($r) $r.rows = $r.rows[0..8] }
Expect-Rejection { param($r) $r.pairsObserved = 11 }
Expect-Rejection { param($r) $r.rows[0].missing = @('native-x64-pin') }
Expect-Rejection { param($r) $r.rows[0].evidence['managed-pin'] = 'true' }
Expect-Rejection { param($r) $r.rows[0].evidence['managed-pin'] = $false }
Expect-Rejection { param($r) $r.rows[0].evidence['extra'] = $true }
'PASS: opt-in guard, 0..10 pairs, partial evidence, permanent holds and nine invalid reports'
if ($Inspect) {
    $raw = & $runner -Inspect
    if ($LASTEXITCODE) { throw 'Inspection unavailable' }
    $local = $raw | ConvertFrom-Json -AsHashtable
    Assert-PlatformReport $local
    "PASS: local report consistent ($($local.pairsObserved)/10 pairs, all held)"
}
exit 0
