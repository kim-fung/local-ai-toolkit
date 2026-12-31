#Requires -Version 7.2
[CmdletBinding(PositionalBinding=$false)]
param()
$ErrorActionPreference='Stop'
Add-Type -LiteralPath "$PSScriptRoot/Corpus.cs"
if ([Corpus]::Cases.Count -ne 8 -or ([Corpus]::Cases.Id | Sort-Object -Unique).Count -ne 8) {throw 'Case count'}
foreach ($item in [Corpus]::Cases) {
    if ($item.Grade(" $($item.Fact.ToLowerInvariant()). ") -ne 'pass' -or
        $item.Grade('') -ne 'incomplete' -or $item.Grade("$($item.Fact). Extra.") -ne 'mismatch' -or
        !$item.Forbidden.Count) {throw "Scoring: $($item.Id)"}
    foreach ($wrong in $item.Forbidden) {
        if ($item.Grade($wrong) -ne 'forbidden') {throw "Counterclaim: $($item.Id)"}
    }
}
$runner="$PSScriptRoot/run.ps1"
$prior=$env:USERPROFILE
$root=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/quality-controls-$([guid]::NewGuid())"
function Assert-Blocked($output,$code,$reason) {
    $result=$output | ConvertFrom-Json
    if ($code -ne 2 -or $result.status -ne 'blocked' -or $result.reason -notlike $reason -or $result.cases) {
        throw "Expected blocked ($reason), got $code $output"
    }
}
try {
    New-Item -ItemType Directory -Path $root | Out-Null
    $env:USERPROFILE=$root
    $pins=Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/../cached-qwen/pins.psd1"
    foreach ($model in 'Small','Medium','Hybrid') {
        $output=& $runner -Model $model
        Assert-Blocked $output $LASTEXITCODE 'opt-in required*'
        if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {continue}
        $output=& $runner -Model $model -RunLocal
        Assert-Blocked $output $LASTEXITCODE 'missing model file'
        $entry=$pins[$model]
        $fake=New-Item -ItemType Directory -Path "$root/.foundry/cache/models/Microsoft/$($entry.Folder)"
        foreach ($name in $entry.Files.Keys) {[IO.File]::WriteAllText("$fake/$name",'invalid synthetic asset')}
        $output=& $runner -Model $model -RunLocal
        Assert-Blocked $output $LASTEXITCODE 'unverified model file'
    }
    # Exercise the public JSON/exit contract against a disposable stand-in for staging.
    Copy-Item -LiteralPath $runner -Destination $root
    foreach ($scenario in 'pass','quality_failure','partial','compiler') {
        $rows=@([Corpus]::Cases | ForEach-Object {"'$($_.Id):pass'"})
        if ($scenario -eq 'quality_failure') {$rows[0]="'east-first:forbidden'"}
        if ($scenario -eq 'partial') {$rows=$rows[0..6]}
        $end=if ($scenario -eq 'compiler') {'exit 1'} else {'exit 0'}
        @('param($Model,[switch]$RunLocal)') + $rows + $end | Set-Content -LiteralPath "$root/stage.ps1"
        $output=& "$root/run.ps1" -RunLocal
        $code=$LASTEXITCODE
        $result=$output | ConvertFrom-Json
        switch ($scenario) {
            'pass' {if ($code -ne 0 -or $result.status -ne 'pass' -or $result.passed -ne 8) {throw 'Pass contract'}}
            'quality_failure' {if ($code -ne 1 -or $result.status -ne $scenario -or $result.passed -ne 7) {throw 'Quality contract'}}
            'partial' {Assert-Blocked $output $code 'partial run'}
            'compiler' {Assert-Blocked $output $code 'compiler or runtime failure'}
        }
    }
} finally {
    $env:USERPROFILE=$prior
    if (Test-Path -LiteralPath $root) {Remove-Item -LiteralPath $root -Recurse -Force}
}
$x64=$IsWindows -and [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'X64'
"PASS: answer rules, counterclaims, opt-in$(if ($x64) {', synthetic cache guards'}) and exit contract; no model loaded.$(if (!$x64) {' Skipped: cache guards, which need Windows x64.'})"
