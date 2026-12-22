#requires -Version 7.4
# Each pair is a conjunction, not a percentage of release readiness.
$criteria = [ordered]@{
    'windows-ml' = 'managed-pin','native-x64-pin'
    'foundry' = 'sdk-archive','lock-pin'
    'windows-ai' = 'imaging-projection','text-projection'
    'ocr' = 'windows-projection','winrt-runtime'
    'ort' = 'managed-archive','native-archive'
    'ollama' = 'adapter-source','exe-hint'
    'llama.cpp' = 'runtime-zip-pin','native-x64-host'
    'lm-studio' = 'adapter-source','exe-hint'
    'electron' = 'host-source','electron-exe-hint'
    'arm64' = 'arm64-os','arm64-process'
}

function Measure-PlatformEvidence([System.Collections.IDictionary]$Evidence) {
    if ($Evidence.Count -ne $criteria.Count) { throw 'Expected exactly ten targets' }
    $score = 0
    $rows = foreach ($id in $criteria.Keys) {
        $facts = $Evidence[$id]
        if ($Evidence.Keys -cnotcontains $id -or $facts -isnot [System.Collections.IDictionary] -or $facts.Count -ne 2) {
            throw 'Invalid target or evidence shape'
        }
        $missing = foreach ($name in $criteria[$id]) {
            if ($facts.Keys -cnotcontains $name -or $facts[$name] -isnot [bool]) { throw 'Expected named boolean evidence' }
            if (!$facts[$name]) { $name }
        }
        if (!$missing) { $score++ }
        [ordered]@{ target=$id; evidence=$facts; missing=@($missing); decision='hold' }
    }
    [ordered]@{ schema='platform-32'; pairsObserved=$score; total=$criteria.Count; rows=$rows }
}

function Assert-PlatformReport([System.Collections.IDictionary]$Report) {
    $facts = @{}
    foreach ($row in $Report.rows) {
        if ($row.target -isnot [string] -or $facts.ContainsKey($row.target)) { throw 'Invalid or repeated target' }
        $facts[$row.target] = $row.evidence
    }
    # Compare the entire canonical structure, including types, row order and holds.
    $expected = Measure-PlatformEvidence $facts
    if (($Report | ConvertTo-Json -Compress -Depth 5) -cne ($expected | ConvertTo-Json -Compress -Depth 5)) {
        throw 'Inconsistent platform report'
    }
}
