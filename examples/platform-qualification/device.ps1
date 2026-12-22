#requires -Version 7.4
# In-memory synthetic evidence only. Never consult the host or accept a release decision.
function Measure-DeviceMatrix([string]$Json) {
    $ErrorActionPreference = 'Stop'
    function Fields($Object, [string[]]$Names) {
        $map = @{}
        foreach ($p in $Object.EnumerateObject()) {
            if (!$Names.Contains($p.Name)) { throw 'Unexpected field' }
            $map.Add($p.Name, $p.Value)
        }
        if ($map.Count -ne $Names.Count) { throw 'Missing field' }
        $map
    }
    function Choice($Value, [string[]]$Options) {
        $text = $Value.GetString()
        if (!$Options.Contains($text)) { throw 'Invalid label' }
        $text
    }
    function Positive($Value) {
        $number = $Value.GetDouble()
        if (![double]::IsFinite($number) -or $number -le 0) { throw 'Invalid measurement' }
        $number
    }
    function Limit($Samples, $Maximum, [switch]$P95) {
        $known = @($Samples | Where-Object { $null -ne $_ } | Sort-Object)
        $value = $null
        $state = 'missing'
        if ($known.Count) {
            $value = $known[-1]
            if ($P95) { $value = $known[[math]::Ceiling(0.95 * $known.Count) - 1] }
            if ($known.Count -eq $Samples.Count) { $state = 'within' }
            if ($value -gt $Maximum) { $state = 'over' }
        }
        [ordered]@{ observed=$value; limit=$Maximum; known=$known.Count; total=$Samples.Count; state=$state }
    }

    $arches = 'x64','Arm64'
    $devices = 'CPU','GPU','NPU'
    $observations = $devices + 'unknown'
    $doc = $null
    try {
        if ($Json.Length -gt 1048576) { throw 'Oversized fixture' }
        $doc = [System.Text.Json.JsonDocument]::Parse($Json)
        $root = Fields $doc.RootElement schema,coldMaxMs,warmP95Ms,peakMiB,rows
        $schema = Choice $root.schema 'synthetic-device-44'
        $coldLimit = Positive $root.coldMaxMs
        $warmLimit = Positive $root.warmP95Ms
        $memoryLimit = Positive $root.peakMiB
        $index = @{}
        foreach ($item in $root.rows.EnumerateArray()) {
            $row = Fields $item os,worker,requested,advertised,samples
            $os = Choice $row.os $arches
            $worker = Choice $row.worker ($arches + 'unknown')
            $target = Choice $row.requested $devices
            $key = "$os/$target"
            $cold = [Collections.Generic.List[double]]::new()
            $warm = [Collections.Generic.List[double]]::new()
            $peaks = [Collections.Generic.List[object]]::new()
            $details = @(foreach ($entry in $row.samples.EnumerateArray()) {
                $s = Fields $entry phase,ms,peakMiB,correct,requestDevice,operators
                $phase = Choice $s.phase cold,warm
                $ms = Positive $s.ms
                if ($phase -eq 'cold') { $cold.Add($ms) } else { $warm.Add($ms) }
                $peak = $null
                if ($s.peakMiB.ValueKind -ne 'Null') { $peak = Positive $s.peakMiB }
                $peaks.Add($peak)
                $request = Choice $s.requestDevice $observations
                # One slot per expected compute partition; retain gaps and known fallback together.
                $ops = Fields $s.operators encode,compute,decode
                $placed = foreach ($name in 'encode','compute','decode') { Choice $ops[$name] $observations }
                $known = @($placed | Where-Object { $_ -ne 'unknown' } | Sort-Object -Unique)
                $coverage = if (!$known.Count) { 'missing' } elseif ($placed -contains 'unknown') { 'partial' } else { 'complete' }
                $placement = if (!$known.Count) { 'unknown' } elseif ($known.Count -gt 1) { 'mixed' } else { $known[0] }
                $fallback = if ($known -ne $target) {
                    if ($known -contains $target) { 'partial' } elseif ($coverage -eq 'complete') { 'full' } else { 'observed-incomplete' }
                } elseif ($coverage -eq 'complete') { 'none' } else { 'unknown' }
                [pscustomobject]@{
                    phase=$phase; ms=$ms; peakMiB=$peak; correct=$s.correct.GetBoolean(); requestDevice=$request
                    operators=$placed; coverage=$coverage; placement=$placement; fallback=$fallback
                }
            })
            $launch = Limit $cold $coldLimit
            $repeat = Limit $warm $warmLimit -P95
            $memory = Limit $peaks $memoryLimit
            $gaps = @(
                if ($worker -ne $os) { 'not-confirmed-native' }
                if (!$details.Count) { 'no-samples' }
                else {
                    if ($details.correct -contains $false) { 'incorrect' }
                    if ($details.requestDevice -ne $target) { 'request-missing-or-different' }
                    if ($details.coverage -ne 'complete') { 'operator-gaps' }
                    if ($details.fallback -match '^(partial|full|observed-incomplete)$') { 'fallback' }
                }
                if ($launch.state -ne 'within') { "cold-$($launch.state)" }
                if ($repeat.state -ne 'within') { "warm-$($repeat.state)" }
                if ($memory.state -ne 'within') { "memory-$($memory.state)" }
            )
            $index.Add($key, [ordered]@{
                target=$key; worker=$worker; advertised=$row.advertised.GetBoolean(); samples=$details
                coldMaxMs=$launch; warmP95Ms=$repeat; peakMiB=$memory; gaps=$gaps; decision='hold'
            })
        }
        $rows = foreach ($arch in $arches) {
            foreach ($device in $devices) {
                $key = "$arch/$device"
                if ($index.ContainsKey($key)) { $index[$key] }
                else { [ordered]@{ target=$key; gaps=@('missing-target'); decision='hold' } }
            }
        }
        [ordered]@{ schema=$schema; decision='hold'; reason='synthetic-only'; rows=$rows }
    } catch {
        throw 'Invalid synthetic device evidence'
    } finally {
        if ($null -ne $doc) { $doc.Dispose() }
    }
}
