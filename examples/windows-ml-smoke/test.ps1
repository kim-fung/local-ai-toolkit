param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'
$smoke = Join-Path $PSScriptRoot 'smoke.ps1'
if (!(Test-Path -LiteralPath $smoke -PathType Leaf)) { throw 'Expected an opt-in smoke.ps1 entry point' }

function Check($code, $expected, [switch]$Enabled, [string]$Batch, [string]$Classify) {
    $params = @{}
    if ($PSBoundParameters.ContainsKey('Batch')) { $params.Batch = $Batch }
    if ($PSBoundParameters.ContainsKey('Classify')) { $params.Classify = $Classify }
    $output = & $smoke -RunLocal:$Enabled @params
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
exit 0
