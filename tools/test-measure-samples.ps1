#requires -Version 7.0
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$measure = Join-Path $PSScriptRoot '../plugins/windows-local-ai/skills/windows-local-ai-verify/scripts/measure-samples.ps1'
$file = Join-Path ([IO.Path]::GetTempPath()) ("samples-[$([guid]::NewGuid())].json")

function Read-Summary([string]$json) {
    [IO.File]::WriteAllText($file, $json)
    & $measure -Path $file
    if ([IO.File]::ReadAllText($file) -cne $json) { throw 'Input changed' }
}

function Assert-Rejected([string]$json) {
    $seen = $false
    try { Read-Summary $json | ForEach-Object { $seen = $true } }
    catch {
        if ($seen -or $_.Exception.Message -cne 'Invalid benchmark file.') { throw }
        return
    }
    throw 'Expected rejection of invalid data'
}

try {
    $row = '{"cohort":"set1","route":"a","phase":"warm","ms":100,"serial":true}'
    $data = "[$row," + $row.Replace('100','300') + ',' + $row.Replace('warm','cold') + ',' +
        $row.Replace('"a"','"b"') + ']'
    $groups = @(Read-Summary $data)
    if ($groups.Count -ne 3) { throw 'Expected separate warm, cold and second route distributions' }
    $warm = $groups.Where({ $_.route -eq 'a' -and $_.phase -eq 'warm' })[0]
    if ($warm.countSamples -ne 2 -or $warm.minMs -ne 100 -or $warm.medianMs -ne 200 -or
        $warm.p95Ms -ne 300 -or $warm.maxMs -ne 300 -or $warm.requestsPerSecond -ne 5) { throw 'Bad warm statistics' }
    foreach ($g in $groups.Where({ $_.phase -eq 'cold' -or $_.route -eq 'b' })) {
        if ($g.countSamples -ne 1 -or $null -ne $g.requestsPerSecond) { throw 'Unsupported rate' }
    }
    $parallel = Read-Summary "[$row,$row]".Replace('true','false')
    if ($null -ne $parallel.requestsPerSecond) { throw 'Overlapping requests cannot establish rate' }
    $cold = Read-Summary "[$row,$row]".Replace('warm','cold')
    if ($null -ne $cold.requestsPerSecond) { throw 'Cold observations must never produce a rate' }
    foreach ($extreme in '1e308','1e-308') {
        $result = Read-Summary "[$row,$row]".Replace('100',$extreme)
        if ($null -ne $result.requestsPerSecond -or ![double]::IsFinite($result.medianMs) -or
            ![double]::IsFinite($result.p95Ms)) { throw 'Do not report overflow or underflow as a valid rate' }
    }
    $series = 20..1 | ForEach-Object { $row.Replace('100',"$_") }
    $many = Read-Summary ('[' + ($series -join ',') + ']')
    if ($many.p95Ms -ne 19 -or $many.medianMs -ne 10.5) { throw 'Expected nearest-rank p95' }
    foreach ($value in '0','-1','null','true','"10"','NaN','1e999','1e-999','[]') {
        Assert-Rejected "[$row,$($row.Replace('100',$value))]"
    }
    foreach ($bad in '[]','{}','[null]','[', $row) { Assert-Rejected $bad }
    foreach ($bad in $row.Replace('set1','other'), $row.Replace('true','false'), $row.Replace('warm','hot'),
        $row.Replace('100','100,"ms":1'), $row.Replace('100','100,"prompt":"private"'),
        $row.Replace('"a"','" "'), $row.Replace('true','"true"'), $row.Replace('"ms":100,','')) {
        Assert-Rejected "[$row,$bad]"
    }
    'Offline sample checks passed.'
} finally { [IO.File]::Delete($file) }
