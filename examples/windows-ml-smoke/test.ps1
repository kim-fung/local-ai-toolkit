param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'
$smoke = Join-Path $PSScriptRoot 'smoke.ps1'
if (!(Test-Path -LiteralPath $smoke -PathType Leaf)) { throw 'Expected an opt-in smoke.ps1 entry point' }

function Check($code, $expected, [switch]$Enabled, [string]$Batch) {
    $params = @{}
    if ($PSBoundParameters.ContainsKey('Batch')) { $params.Batch = $Batch }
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
exit 0
