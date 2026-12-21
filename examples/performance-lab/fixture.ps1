#requires -Version 7.0
# Five note shapes, four independent repeats. All observations are invented.
foreach ($i in 0..19) {
    $shape = $i % 5
    $tokens = @(24,32,40,48,64)[$shape]
    foreach ($phase in 'cold','warm') {
        $routes = if ($i % 2) { 'candidate','baseline' } else { 'baseline','candidate' }
        foreach ($route in $routes) {
            $first = 120 + 20*$shape + 5*($i % 4)
            if ($phase -eq 'cold') { $first += 1800 }
            $interval = 40
            $peak = 2450 + 25*$shape
            if ($route -eq 'candidate') {
                $first += 30
                $interval = 25
                $peak += 350
            }
            if ($i -eq 17) { $first += 450 }
            $last = $first + ($tokens-1)*$interval
            [pscustomobject]@{
                source='synthetic'; cohort='laptop-ac-v1'; workload='notes-v2'; rubric='facts-v1'
                route=$route; phase=$phase; trial="note-$shape-r$([math]::Floor($i/5))"
                serial=$true; status='ok'; fallback=$false; accepted=$true
                ttftMs=$first; lastTokenMs=$last; ms=$last+15; outputTokens=$tokens; peakMiB=$peak
            }
        }
    }
}
