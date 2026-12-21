param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'
$smoke = Join-Path $PSScriptRoot 'smoke.ps1'
if (!(Test-Path -LiteralPath $smoke -PathType Leaf)) { throw 'Expected an opt-in smoke.ps1 entry point' }

function Check($code, $expected, [switch]$Enabled) {
    $output = & $smoke -RunLocal:$Enabled
    $actual = $LASTEXITCODE
    $output
    if ($code -eq 0 -and $actual -eq 2) { exit 2 }
    if ($actual -ne $code -or ($output -join "`n") -notmatch $expected) {
        throw "Expected exit $code and $expected; got $actual and $output"
    }
}

Check 2 '^BLOCKED: opt-in'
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
