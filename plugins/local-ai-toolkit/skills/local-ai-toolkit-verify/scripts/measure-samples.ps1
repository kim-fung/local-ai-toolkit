#requires -Version 7.0
# With permission only: summarize one trusted local JSON file. No workload or device probes.
[CmdletBinding()]
param([string]$Path)

$ErrorActionPreference = 'Stop'
if ($Path -notmatch '\A(?:[a-z]:[\\/]|/(?!/))[^:\r\n]*\.json\z' -or
    ![IO.Path]::IsPathFullyQualified($Path)) {
    throw 'Supply an absolute local .json file path with -Path.'
}

$stream = $doc = $null
$groups = [ordered]@{}
$cohort = $null
try {
    $stream = [IO.File]::OpenRead($Path)
    $doc = [System.Text.Json.JsonDocument]::Parse($stream)
    if (!$doc.RootElement.GetArrayLength()) { throw 'Empty array' }
    foreach ($row in $doc.RootElement.EnumerateArray()) {
        $fields = @{}
        foreach ($property in $row.EnumerateObject()) {
            if ($property.Name -cnotin 'cohort','route','phase','ms','serial') { throw 'Unexpected field' }
            $fields.Add($property.Name, $property.Value)
        }
        $id = $fields.cohort.GetString()
        $route = $fields.route.GetString()
        $phase = $fields.phase.GetString()
        $ms = $fields.ms.GetDouble()
        $serial = $fields.serial.GetBoolean()
        if ($id -cnotmatch '\A[a-z][a-z0-9-]{0,31}\z' -or $route -cnotmatch '\A[a-z][a-z0-9-]{0,31}\z' -or
            $phase -cnotin 'cold','warm' -or ![double]::IsFinite($ms) -or $ms -le 0) { throw 'Invalid sample' }
        if ($null -eq $cohort) { $cohort = $id; $isSerial = $serial }
        if ($id -cne $cohort -or $serial -ne $isSerial) { throw 'Different test conditions' }
        $key = "$route/$phase"
        if (!$groups.Contains($key)) { $groups[$key] = [Collections.Generic.List[double]]::new() }
        $groups[$key].Add($ms)
    }
} catch {
    throw 'Invalid benchmark file.'
} finally {
    if ($null -ne $doc) { $doc.Dispose() }
    if ($null -ne $stream) { $stream.Dispose() }
}

foreach ($key in $groups.Keys) {
    $route, $phase = $key.Split('/')
    $times = $groups[$key]
    $times.Sort()
    $n = $times.Count
    $middle = [int][math]::Floor($n / 2)
    $median = $times[$middle]
    if ($n % 2 -eq 0) {
        $lower = $times[$middle - 1]
        $median = $lower + ($median - $lower) / 2
    }
    $rate = $null
    if ($isSerial -and $phase -eq 'warm' -and $n -ge 2) {
        $total = 0.0
        foreach ($time in $times) { $total += $time }
        $candidate = 1000.0 * $n / $total
        if ([double]::IsFinite($candidate) -and $candidate -gt 0) { $rate = $candidate }
    }
    [pscustomobject]@{
        cohort = $cohort; route = $route; phase = $phase; countSamples = $n
        minMs = $times[0]; medianMs = $median; p95Ms = $times[[math]::Ceiling(0.95 * $n) - 1]
        maxMs = $times[$n - 1]; requestsPerSecond = $rate
    }
}
