#Requires -Version 7.0
[CmdletBinding()]
param([switch]$RunLocal, [string]$Directory)
$ErrorActionPreference='Stop'
function Check([string[]]$Arguments, [int]$Code, [string]$Pattern) {
    $lines=@(& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" @Arguments)
    if ($LASTEXITCODE -ne $Code -or !($lines -match $Pattern)) { throw "Unexpected exit $LASTEXITCODE or output: $lines" }
    $lines
}
$ms='[0-9]{1,12}\.[0-9]{3}'
$twoPlaces='[0-9]{1,12}\.[0-9]{2}'
function Assert-Startup([string]$Cold,[string]$Peak) {
    if ($Cold -cnotmatch "^coldMs=($ms) sessionMs=($ms) firstMs=($ms)\z") {throw 'Invalid startup format'}
    $total,$session,$first=[decimal]$Matches[1],[decimal]$Matches[2],[decimal]$Matches[3]
    # Independently rounded components can exceed the rounded total by one microsecond.
    if ($total -le 0 -or $session -le 0 -or $first -le 0 -or $session+$first -gt $total+0.001d) {
        throw 'Invalid startup times'
    }
    if ($Peak -cnotmatch "^peakWorkingSetMiB=($twoPlaces)\z" -or [decimal]$Matches[1] -le 0) {throw 'Invalid peak memory'}
}
function Assert-Run([string[]]$Rows) {
    if ($Rows.Count -ne 48) {throw 'Expected eight workers with six rows each'}
    $offset=0
    foreach ($pair in 1..4) {
        $order=if ($pair % 2) {'FP32','Compact'} else {'Compact','FP32'}
        foreach ($export in $order) {
            $id="pair=$pair export=$export "
            $block=$Rows[$offset..($offset+5)]
            if ($block -cnotmatch "^$id") {throw "Unexpected worker order at $id"}
            Assert-Startup $block[0].Substring($id.Length) $block[5].Substring($id.Length)
            $offset+=6
            foreach ($tokens in 10,130) {
                foreach ($limit in 1,2) {
                    $key="${id}tokens=$tokens limit=$limit"
                    $cell=@($block -cmatch "^$key ")
                    $pattern="^$key observed=[1-$limit] n=20 p50Ms=($ms) p95Ms=($ms) requestsPerSec=($twoPlaces) sortedMs=($ms(?:,$ms){19})\z"
                    if ($cell.Count -ne 1 -or $cell[0] -cnotmatch $pattern -or [decimal]$Matches[3] -le 0) {throw "Invalid $key"}
                    $samples=[decimal[]]($Matches[4] -split ',')
                    $previous=0
                    foreach ($sample in $samples) {
                        if ($sample -le 0 -or $sample -lt $previous) {throw "Invalid samples at $key"}
                        $previous=$sample
                    }
                    if ($samples[9] -ne [decimal]$Matches[1] -or $samples[18] -ne [decimal]$Matches[2]) {throw "Invalid percentiles at $key"}
                }
            }
        }
    }
}

Check @('-Directory',$PSScriptRoot) 2 'opt-in required'
Check @('-RunLocal') 2 'pre-staged'
$cold='coldMs=9.000 sessionMs=5.000 firstMs=2.000'
$peak='peakWorkingSetMiB=15.00'
Assert-Startup $cold $peak
foreach ($field in 'coldMs','sessionMs','firstMs','peakWorkingSetMiB') {
    foreach ($bad in '','NaN','Infinity','1..2','-1.000','0.000','-1.00','0.00','1.000 extra') {
        $pattern="${field}=\S+"
        try {Assert-Startup ($cold -replace $pattern,"$field=$bad") ($peak -replace $pattern,"$field=$bad")}
        catch {continue}
        throw "Accepted invalid $field=$bad"
    }
}
$rejected=$false
try {Assert-Startup 'coldMs=6.000 sessionMs=5.000 firstMs=2.000' $peak} catch {$rejected=$true}
if (!$rejected) {throw 'Accepted components exceeding cold time'}
Write-Output 'PASS: benchmark guards and 37 invalid startup/memory cases'
$saved=Get-Content -LiteralPath "$PSScriptRoot/workers.txt"
Assert-Run $saved
foreach ($change in @(
    @('n=20','n=19'), @('p50Ms=\S+','p50Ms=999.000'), @('p95Ms=\S+','p95Ms=0.001'),
    @('requestsPerSec=\S+','requestsPerSec=-1.00'), @('sortedMs=[^,]+,','sortedMs='),
    @('sortedMs=[^,]+,','sortedMs=999.000,')
)) {
    $altered=$saved.Clone()
    $altered[1]=$saved[1] -replace $change[0],$change[1]
    try {Assert-Run $altered} catch {continue}
    throw "Accepted altered measurement: $($change[0])"
}
Write-Output 'PASS: saved 8 workers, 32 cases, 640 samples, p50/p95 and 6 altered warm cases'
if (!$RunLocal) {return}
if (!$Directory) {throw 'Select a pre-staged -Directory'}
$missing=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/missing-$([guid]::NewGuid())"
Check @('-RunLocal','-Directory',$missing) 2 'check staged'
$rows=@(Check @('-RunLocal','-Directory',$Directory) 0 '^PASS: 8 fresh workers')
Assert-Run ($rows -cmatch '^pair=')
$rows
Write-Output 'PASS: worker order, startup, peak and all 32 warm cells'
