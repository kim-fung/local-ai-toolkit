#Requires -Version 7.0
[CmdletBinding()]
param([switch]$RunLocal, [string]$Directory)
$ErrorActionPreference='Stop'
function Check([string[]]$Arguments, [int]$Code, [string]$Pattern) {
    $lines=@(& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" @Arguments)
    if ($LASTEXITCODE -ne $Code -or !($lines -match $Pattern)) { throw "Unexpected exit $LASTEXITCODE or output: $lines" }
    $lines
}
Check @('-Directory',$PSScriptRoot) 2 'opt-in required'
Check @('-RunLocal') 2 'pre-staged'
Write-Output 'PASS: benchmark guards'
if (!$RunLocal) {return}
if (!$Directory) {throw 'Select a pre-staged -Directory'}
$missing=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/missing-$([guid]::NewGuid())"
Check @('-RunLocal','-Directory',$missing) 2 'check staged'
$rows=@(Check @('-RunLocal','-Directory',$Directory) 0 '^PASS: 8 fresh workers')
$rows
$expected=foreach ($pair in 1..4) {
    $order=if ($pair % 2) {'FP32','Compact'} else {'Compact','FP32'}
    foreach ($export in $order) {
        $id="pair=$pair export=$export"
        $id
        foreach ($field in 'coldMs','peakWorkingSetMiB') {
            if (@($rows -match "^$id $field=").Count -ne 1) {throw "Missing or duplicate $id $field"}
        }
        foreach ($tokens in 10,130) {
            foreach ($limit in 1,2) {
                $key="$id tokens=$tokens limit=$limit"
                $cell=@($rows -match "^$key ")
                if ($cell.Count -ne 1 -or $cell[0] -notmatch "^$key observed=([1-$limit]) n=20 p50Ms=([0-9.]+) p95Ms=([0-9.]+) requestsPerSec=([0-9.]+)$" -or
                    [double]$Matches[2] -le 0 -or [double]$Matches[3] -lt [double]$Matches[2] -or [double]$Matches[4] -le 0) {throw "Invalid $key"}
            }
        }
    }
}
$actual=($rows -match ' coldMs=') -replace ' coldMs=.*',''
if (($actual -join ',') -cne ($expected -join ',')) {throw 'Unexpected worker order'}
Write-Output 'PASS: worker order and all 32 warm cells'
