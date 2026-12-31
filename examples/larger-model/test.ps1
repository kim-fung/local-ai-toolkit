#requires -Version 7.4
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$fixture = Join-Path $PSScriptRoot ".local/test-$([guid]::NewGuid())"
try {
    $cache = New-Item -ItemType Directory -Path "$fixture/.local" -Force
    Copy-Item "$PSScriptRoot/run.ps1" $fixture
    function Assert-Blocked($Stage, [switch]$OptIn) {
        $options = @(if ($OptIn) { '-RunLocal' })
        $result = pwsh -NoProfile -File "$fixture/run.ps1" @options | ConvertFrom-Json
        if ($LASTEXITCODE -ne 2 -or $result.status -ne 'blocked' -or $result.stage -ne $Stage -or
            $result.PSObject.Properties['passed'] -or $result.PSObject.Properties['cases']) {
            throw "Guard failed: $Stage"
        }
    }
    Assert-Blocked 'approval'
    if ($IsWindows -and [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'X64') {
        Assert-Blocked 'runtime pin' -OptIn
        $stream = [IO.File]::Create("$cache/runtime.zip")
        try { $stream.SetLength(15918662) } finally { $stream.Dispose() }
        Assert-Blocked 'runtime pin' -OptIn
        if (@(Get-ChildItem $cache -Force).Count -ne 1) { throw 'Unexpected extraction' }
    }
    if ($IsWindows -and [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'X64') { 'Larger-model guards passed' } else { 'Larger-model approval guard passed. Skipped: runtime guards, which need Windows x64' }
} finally {
    if (Test-Path $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
