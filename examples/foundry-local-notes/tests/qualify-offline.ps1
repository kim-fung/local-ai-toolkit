#requires -Version 7.2
param([switch]$Full)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$source = Split-Path $PSScriptRoot
$fixture = "$source/.local-deps/test-$([guid]::NewGuid())"

function Expect($root, $stage, $code, [string[]]$options = @()) {
    $json = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File "$root/qualify-offline.ps1" @options
    if ($LASTEXITCODE -ne $code -or @($json).Count -ne 1) { throw "Unexpected exit or output: $stage" }
    $report = $json | ConvertFrom-Json
    if ($report.stage -ne $stage -or $report.status -ne 'blocked' -or
        $report.managerStarted -ne $false -or $report.inferenceRun -ne $false) { throw "Unsafe result: $stage" }
    if ($stage -eq 'isolation') {
        if ($report.verifiedPackages -ne 17 -or $report.verifiedBytes -ne 270976886 -or
            $report.blockers -notcontains 'process-info-possible' -or
            $report.blockers -notcontains 'empty-catalog-defaults-to-azure') { throw 'Missing SDK evidence' }
    } elseif ($report.verifiedPackages -ne 0) { throw 'Untrusted feed counted' }
    "PASS: $stage (exit $code)"
}

try {
    $feed = "$fixture/.local-deps/feed"
    [void](New-Item -ItemType Directory -Path $feed -Force)
    Copy-Item "$source/qualify-offline.ps1" $fixture
    Expect $fixture arguments 2 @('--approve-registration')
    Set-Content "$fixture/packages.lock.json" '{}'
    Expect $fixture lock 2
    Copy-Item "$source/packages.lock.json" $fixture -Force
    Expect $fixture feed 2
    $lock = Get-Content "$fixture/packages.lock.json" -Raw | ConvertFrom-Json -AsHashtable
    foreach ($target in $lock.dependencies.Values) {
        foreach ($entry in $target.GetEnumerator()) {
            $name = "$($entry.Key).$($entry.Value.resolved).nupkg".ToLowerInvariant()
            if ($name -notmatch '^[a-z0-9.]+$') { throw 'Unexpected package name' }
            Set-Content -LiteralPath "$feed/$name" 'not a package'
        }
    }
    Expect $fixture feed 2
    if ($Full) { Expect $source isolation 3 }
} finally {
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
