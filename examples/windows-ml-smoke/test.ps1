param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'
$smoke = Join-Path $PSScriptRoot 'smoke.ps1'
if (!(Test-Path $smoke -PathType Leaf)) { throw 'Expected an opt-in smoke.ps1 entry point' }

function Check($code, $expected, $flags) {
    $output = & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File $smoke @flags
    $actual = $LASTEXITCODE
    $output
    if ($actual -ne $code -or ($output -join "`n") -notmatch $expected) {
        throw "Expected exit $code and $expected; got $actual and $output"
    }
}

Check 2 '^BLOCKED: opt-in' @()
if (!$RunLocal) { exit 2 }
$profilePath = $env:USERPROFILE
try {
    $env:USERPROFILE = Join-Path $env:TEMP ([guid]::NewGuid())
    Check 2 '^BLOCKED: runtime' @('-RunLocal')
} finally { $env:USERPROFILE = $profilePath }

Check 0 'PASS: 5,7\r?\nPASS: -3,0\r?\nPASS: rejected malformed shape' @('-RunLocal')
