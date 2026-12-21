param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'
$smoke = Join-Path $PSScriptRoot 'smoke.ps1'
if (!(Test-Path -LiteralPath $smoke -PathType Leaf)) { throw 'Expected an opt-in smoke.ps1 entry point' }

function Check($code, $expected, [switch]$Enabled, [string]$Batch, [string]$Classify, [switch]$Train) {
    $params = @{}
    if ($PSBoundParameters.ContainsKey('Batch')) { $params.Batch = $Batch }
    if ($PSBoundParameters.ContainsKey('Classify')) { $params.Classify = $Classify }
    $output = & $smoke -RunLocal:$Enabled -Train:$Train @params
    $actual = $LASTEXITCODE
    if ($code -eq 1) { "Expected rejection: $output" } else { $output }
    if ($code -eq 0 -and $actual -eq 2) { exit 2 }
    if ($actual -ne $code -or ($output -join "`n") -notmatch $expected) {
        throw "Expected exit $code and $expected; got $actual and $output"
    }
}

Check 2 '^BLOCKED: opt-in'
Check 2 '^BLOCKED: opt-in' -Batch '7,3,2,3'
Check 2 '^BLOCKED: opt-in' -Classify 'ff0080'
Check 2 '^BLOCKED: opt-in' -Train
if (!$RunLocal) { exit 2 }
$profilePath = $env:USERPROFILE
$fixture = Join-Path $env:TEMP "winml-test-$([guid]::NewGuid())"
$null = New-Item -ItemType Directory -Path $fixture
try {
    $env:USERPROFILE = $fixture
    Check 2 '^BLOCKED: runtime' -Enabled
    $ml = 'microsoft.windows.ai.machinelearning/2.5.96'
    foreach ($path in @(
        "$ml/lib/net8.0-windows10.0.17763.0/Microsoft.ML.OnnxRuntime.dll",
        "$ml/runtimes/win-x64/native/onnxruntime.dll",
        'system.numerics.tensors/9.0.0/lib/net8.0/System.Numerics.Tensors.dll'
    )) {
        $null = New-Item -ItemType File -Force -Path "$fixture/.nuget/packages/$path"
    }
    Check 2 '^BLOCKED: runtime DLL hash mismatch' -Enabled
    Check 2 '^BLOCKED: runtime DLL hash mismatch' -Enabled -Train
} finally {
    $env:USERPROFILE = $profilePath
    Remove-Item -LiteralPath $fixture -Recurse -Force
}

Check 0 'PASS: 5,7\r?\nPASS: -3,0\r?\nPASS: rejected malformed shape' -Enabled
Check 0 '^order,balanceA,balanceB,decision\n1,5,0,SHIP\n2,-3,1,HOLD\n3,6,-1,HOLD\n4,1000000,-1000000,HOLD$' -Enabled -Batch '7,3,2,3;1,2,4,1;9,1,3,2;1000000,0,0,1000000'
Check 1 '^FAIL: order 1 requires' -Enabled -Batch ''
Check 1 '^FAIL: order 2 requires' -Enabled -Batch '7,3,2,3;1,2,3'
Check 1 '^FAIL: order 1 field 3 requires' -Enabled -Batch '7,3,-1,0'
Check 1 '^FAIL: order 1 field 4 requires' -Enabled -Batch '7,3,1,NaN'
Check 1 '^FAIL: order 1 field 1 requires' -Enabled -Batch '1000001,3,2,3'
Check 1 '^FAIL: maximum 100 orders$' -Enabled -Batch (('1,2,3,4;' * 100) + '1,2,3,4')
Write-Output 'PASS: smoke and batch checks'

# Build the input from independent byte triples, including R/B reversal and ties.
$samples = @((255, 17, 2), (2, 17, 255), (0, 128, 16), (0, 0, 0), (255, 255, 255), (8, 9, 9), (32, 4, 32))
$colors = foreach ($sample in $samples) { '{0:X2}{1:X2}{2:X2}' -f $sample }
$lines = @(& $smoke -RunLocal -Classify (($colors -join ';').ToLowerInvariant()))
if ($LASTEXITCODE -ne 0 -or $lines.Count -ne $samples.Count + 1 -or
    $lines[0] -cne 'rgb,redScore,greenScore,blueScore,label') { throw "Unexpected classifier report: $lines" }
$rows = $lines | ConvertFrom-Csv
for ($i = 0; $i -lt $samples.Count; $i++) {
    $r, $g, $b = $samples[$i]
    $sum = $r + $g + $b
    $label = if ($r -ge $g -and $r -ge $b) { 'RED' } elseif ($g -ge $b) { 'GREEN' } else { 'BLUE' }
    $row = $rows[$i]
    if ($row.rgb -cne $colors[$i] -or $row.label -cne $label -or
        [single]$row.redScore -ne (3*$r - $sum)/256 -or
        [single]$row.greenScore -ne (3*$g - $sum)/256 -or
        [single]$row.blueScore -ne (3*$b - $sum)/256) { throw "Wrong scores or label: $row" }
}
Check 1 '^FAIL: choose either' -Enabled -Batch '7,3,2,3' -Classify 'ff0080'
Check 1 '^FAIL: swatch 1 requires' -Enabled -Classify ''
Check 1 '^FAIL: swatch 2 requires' -Enabled -Classify 'FFFFFF;00GG00'
Check 1 '^FAIL: maximum 100 swatches$' -Enabled -Classify (('000000;' * 100) + 'FFFFFF')
Write-Output 'PASS: classifier scores, channel order, labels, ties and invalid inputs'

Check 1 '^FAIL: use -Train alone' -Enabled -Train -Batch ''
Check 1 '^FAIL: use -Train alone' -Enabled -Train -Classify 'ffffff'
$trained = @(& $smoke -RunLocal -Train)
if ($LASTEXITCODE -ne 0 -or $trained.Count -ne 11 -or
    $trained[0] -cne 'PASS: ORT 1.28.3 IR 8 opset 13 regions v1 xy FLOAT[1,2] -> scores FLOAT[1,3]' -or
    $trained[1] -cne 'x,y,west,east,north,label' -or
    $trained[8] -cne 'PASS: 64 training points; 6 held out; rejected widths 1 and 3 and IR 99' -or
    $trained[10] -cnotmatch '^ms session=(\d+\.\d+) first=(\d+\.\d+) warm100Total=(\d+\.\d+)$') {
    throw "Unexpected training report: $trained"
}
foreach ($index in 1..3) {
    if ([double]$Matches[$index] -le 0) { throw 'Missing elapsed time' }
}
# Rectangle midpoints follow from the integer grid bounds, independently of Fit and graph encoding.
$regions = @((1.5,1.5,'WEST'), (5.5,1.5,'EAST'), (3.5,5.5,'NORTH'))
$points = @((0.5,2), (6.5,2), (3.5,6), (3.25,1), (3.75,1), (1,5.25))
$rows = $trained[1..7] | ConvertFrom-Csv
for ($i = 0; $i -lt $points.Count; $i++) {
    $x, $y = $points[$i]
    $row = $rows[$i]
    if ([double]$row.x -ne $x -or [double]$row.y -ne $y) { throw "Wrong held-out point: $row" }
    $expected = if ($y -ge 4) { 'NORTH' } elseif ($x -lt 3.5) { 'WEST' } else { 'EAST' }
    if ($row.label -cne $expected) { throw "Wrong region: $row" }
    foreach ($region in $regions) {
        $cx, $cy, $name = $region
        $distanceSquared = ($x-$cx)*($x-$cx) + ($y-$cy)*($y-$cy)
        if ([double]$row.$name -ne $x*$x + $y*$y - $distanceSquared) { throw "Wrong $name score: $row" }
    }
}
# Compute distances directly. Decisions need not agree with the true rectangular regions.
$matrix = [int[]]::new(9)
foreach ($x4 in 1..27 | Where-Object { $_ % 2 }) {
    foreach ($y4 in 1..27 | Where-Object { $_ % 2 }) {
        $truth = if ($y4 -gt 14) {2} elseif ($x4 -gt 14) {1} else {0}
        $distances = @(foreach ($r in $regions) {
            $dx = $x4 - 4*$r[0]
            $dy = $y4 - 4*$r[1]
            $dx*$dx + $dy*$dy
        })
        $best=0
        foreach($k in 1,2) { if ($distances[$k] -lt $distances[$best]) { $best=$k } }
        $matrix[3*$truth+$best]++
    }
}
if ($trained[9] -cne "challenge actual-by-predicted WEST,EAST,NORTH: $($matrix -join ',')" -or
    $matrix[0]+$matrix[4]+$matrix[8] -ge 196) {throw 'Wrong held-out challenge matrix'}
$trained
exit 0
