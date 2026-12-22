#requires -Version 7.4
[CmdletBinding(PositionalBinding=$false)]
param([switch]$Report)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/device.ps1"

function Sample($Phase, $Ms, $Device) {
    [ordered]@{
        phase=$Phase; ms=$Ms; peakMiB=256; correct=$true; requestDevice=$Device
        operators=[ordered]@{ encode=$Device; compute=$Device; decode=$Device }
    }
}
function Assess($Fixture) { Measure-DeviceMatrix ($Fixture | ConvertTo-Json -Compress -Depth 8) }
function Reject($Text) {
    try { $null = Measure-DeviceMatrix $Text } catch {
        if ($_.Exception.Message -eq 'Invalid synthetic device evidence') { return }
        throw
    }
    throw 'Invalid synthetic evidence accepted'
}

$rows = foreach ($arch in 'x64','Arm64') {
    foreach ($device in 'CPU','GPU','NPU') {
        [ordered]@{
            os=$arch; worker=$arch; requested=$device; advertised=$true
            samples=@(Sample cold 500 $device; Sample warm 50 $device)
        }
    }
}
$fixture = [ordered]@{ schema='synthetic-device-44'; coldMaxMs=500; warmP95Ms=50; peakMiB=256; rows=$rows }
$baseline = Assess $fixture
if ($baseline.rows.Count -ne 6) { throw 'Lost target' }
foreach ($r in $baseline.rows) {
    if ($r.gaps.Count -or $r.decision -ne 'hold' -or $r.samples.Count -ne 2 -or
        ($r.samples.fallback -ne 'none') -or ($r.samples.coverage -ne 'complete') -or
        ($r.samples.placement -ne $r.target.Split('/')[1])) { throw 'Positive control failed' }
}

# Use one small row to exercise raw duplicate keys and structural mutations.
$fixture.rows = @($rows[0])
$json = $fixture | ConvertTo-Json -Compress -Depth 8
$bad = @(
    $json.Replace('synthetic-device-44','platform-32')
    $json.Replace('"rows":','"decision":"pass","rows":')
    $json.Replace('"os":','"os":"x64","os":')
    $json.Replace('"os":','"OS":')
    $json.Replace('"worker":"x64",','')
    $json.Replace('"CPU"','"cpu"')
    $json.Replace('"warm"','"hot"')
    $json.Replace('"correct":true','"correct":"true"')
    $json.Replace('"advertised":true','"advertised":1')
    $json.Replace('"decode":"CPU"','"decode":null')
    $json.Replace('"encode":','"encode":"CPU","encode":')
    $json.Replace('"compute":','"flag":true,"compute":')
    $json.Replace('"ms":50','"ms":-1')
    $json.Replace('"ms":50,','"ms":"50",')
    $json.Replace('"coldMaxMs":500','"coldMaxMs":0')
    $json.Replace('"peakMiB":256','"peakMiB":1e999')
    $json.Replace('"operators":{','"operators":[{').Replace('"decode":"CPU"}', '"decode":"CPU"}]')
    $json.Substring(1)
)
foreach ($text in $bad) { Reject $text }
$fixture.rows = @($rows[0],$rows[0])
Reject ($fixture | ConvertTo-Json -Compress -Depth 8)
$fixture.rows = @($rows[0])
$onlyWarm = Sample warm 5 CPU
$onlyWarm.requestDevice = 'GPU'
$rows[0].samples = @($onlyWarm)
$rows[0].worker = 'unknown'
$single = (Assess $fixture).rows[0]
if ($single.gaps -join ',' -ne 'not-confirmed-native,request-missing-or-different,cold-missing' -or
    $single.samples[0].placement -ne 'CPU') { throw 'Conflated request and operator evidence' }
$rows[0].worker = 'x64'
$rows[0].samples = @()
$empty = Assess $fixture
if ($empty.rows[0].gaps -join ',' -ne 'no-samples,cold-missing,warm-missing,memory-missing' -or
    $empty.rows[5].gaps[0] -ne 'missing-target') { throw 'Credited absent evidence' }

$fixture.rows = $rows
$rows[0].samples = @(Sample cold 500 CPU; Sample warm 900 CPU; 1..19 | ForEach-Object { Sample warm 50 CPU })
$rows[1].samples[0].operators.decode = 'CPU'
$rows[1].samples[1].operators.compute = 'unknown'
$rows[2].samples[0].operators = (Sample cold 500 unknown).operators
$rows[2].samples[1].operators = (Sample warm 50 CPU).operators
$rows[3].worker = 'x64'
$rows[3].samples[0].ms = 501
$rows[3].samples[1].ms = 51
$rows[3].samples[1].peakMiB = 257
$rows[4].samples[0].peakMiB = $null
$rows[4].samples[0].requestDevice = 'unknown'
$rows[4].samples[1].correct = $false
$rows[4].samples[1].operators = (Sample warm 50 unknown).operators
$rows[4].samples[1].operators.encode = 'CPU'
$rows[5].advertised = $false
$result = Assess $fixture
$cpu,$gpu,$npu,$emulated,$partial,$native = $result.rows
if ($cpu.warmP95Ms.observed -ne 50 -or $cpu.warmP95Ms.total -ne 20 -or $cpu.gaps.Count) { throw 'Nearest rank changed' }
if ($gpu.samples[0].placement -ne 'mixed' -or $gpu.samples[0].fallback -ne 'partial' -or
    $gpu.samples[1].coverage -ne 'partial' -or $gpu.samples[1].fallback -ne 'unknown' -or
    $gpu.gaps -join ',' -ne 'operator-gaps,fallback') { throw 'Mixed or unknown GPU work erased' }
if ($npu.samples[0].coverage -ne 'missing' -or $npu.samples[0].placement -ne 'unknown' -or
    $npu.samples[1].placement -ne 'CPU' -or $npu.samples[1].fallback -ne 'full') { throw 'NPU flag or request counted as execution' }
if ($emulated.gaps -join ',' -ne 'not-confirmed-native,cold-over,warm-over,memory-over') { throw 'Architecture or budget failure hidden' }
if ($partial.gaps -join ',' -ne 'incorrect,request-missing-or-different,operator-gaps,fallback,memory-missing' -or
    $partial.samples[1].fallback -ne 'observed-incomplete') { throw 'Missing evidence treated as success' }
if ($native.gaps.Count -or ($result.rows.decision -ne 'hold')) { throw 'Flag overrode evidence or hold changed' }
if ($result.decision -cne 'hold' -or $result.reason -cne 'synthetic-only') { throw 'Missing qualification boundary' }
if ($Report) { $result | ConvertTo-Json -Depth 8 }
else {
    'HOLD: synthetic data only. No hardware is qualified.'
    foreach ($row in $result.rows) {
        $issues=if ($row.gaps.Count) { $row.gaps -join ', ' } else { 'no fixture gaps' }
        "$($row.target): $issues"
    }
    "PASS: six synthetic targets, placement and budget controls, $($bad.Count + 1) schema refusals; all held"
}
