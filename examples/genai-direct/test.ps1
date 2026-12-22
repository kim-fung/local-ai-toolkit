#Requires -Version 7.0
# No real model access. The negative test needs the local toolchain and feed.
$ErrorActionPreference = 'Stop'
$runner = "$PSScriptRoot/run.ps1"
$result = & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File $runner
if ($LASTEXITCODE -ne 2 -or $result -notmatch 'opt-in required') { throw 'default guard failed' }
'PASS: default refuses execution'

. "$PSScriptRoot/../ort-runtime.ps1"
function Block($reason) { throw $reason }
$fake = Join-Path $PSScriptRoot ".local-deps/test-$([guid]::NewGuid())"
Assert-LocalRuntimePath $fake
$dir = "$fake/.foundry/cache/models/Microsoft/qwen3-1.7b-generic-cpu-2/v2"
$start = [Diagnostics.ProcessStartInfo]::new("$PSHOME/pwsh.exe")
$start.UseShellExecute = $false
$start.RedirectStandardOutput = $true
$start.Environment['USERPROFILE'] = $fake
foreach ($item in '-NoProfile','-NonInteractive','-File',$runner,'-RunLocal') { $start.ArgumentList.Add($item) }
New-Item -ItemType Directory -Path $dir | Out-Null
try {
    Set-Content -LiteralPath "$dir/tokenizer_config.json" -Value '{}'
    $child = [Diagnostics.Process]::Start($start)
    try {
        $result = $child.StandardOutput.ReadToEnd()
        $child.WaitForExit()
        if ($child.ExitCode -ne 2 -or $result -notmatch 'digest mismatch: tokenizer_config.json') { throw 'altered sidecar not rejected as expected' }
        'PASS: altered tokenizer configuration rejected'
    } finally { $child.Dispose() }
} finally { Remove-Item -LiteralPath $fake -Recurse -Force }
