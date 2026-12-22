#Requires -Version 7.0
param(
    [Parameter(Mandatory)][ValidateSet('search','info','recommend','providers','compare','runtime')][string]$Action,
    [string]$Task, [string]$Memory, [string]$Model, [string]$Other,
    [string]$Provider, [string]$Architecture, [switch]$Offline, [switch]$Json
)
$ErrorActionPreference = 'Stop'
function Reject([string]$Reason) {
    [Console]::Error.WriteLine($Reason)
    exit 2
}

if (($Action -ne 'runtime' -and $PSBoundParameters.ContainsKey('Json')) -or
    ($Action -eq 'runtime' -and @($PSBoundParameters.Keys | Where-Object { $_ -notin 'Action','Json' }).Count)) {
    Reject 'Use -Action runtime with optional -Json only. Other actions do not support -Json.'
}
function Assert-Fields([Text.Json.JsonElement]$Element, [string[]]$Allowed) {
    $keys=@{}
    foreach ($property in $Element.EnumerateObject()) {
        if ($property.Name -cnotin $Allowed -or $keys.ContainsKey($property.Name)) { throw 'Unexpected or duplicate catalog field.' }
        $keys[$property.Name]=$true
    }
}
function Read-Catalog([string]$Text) {
    # Check decoded keys before ConvertFrom-Json can silently collapse duplicates.
    $document=[Text.Json.JsonDocument]::Parse($Text,[Text.Json.JsonDocumentOptions]::new())
    try {
        Assert-Fields $document.RootElement @('schemaVersion','version','reviewed','entries')
        $fields='id','route','task','evidence','quality','availability','architecture','report','name','license','source','note','storageBytes','scope','nominalMillions','memoryNote'
        foreach ($item in $document.RootElement.GetProperty('entries').EnumerateArray()) { Assert-Fields $item $fields }
    } finally { $document.Dispose() }
    $catalog=$Text | ConvertFrom-Json -NoEnumerate
    $legacy=$catalog.schemaVersion -eq 1 -and $Action -eq 'runtime'
    if ($catalog.schemaVersion -isnot [long] -or (!$legacy -and $catalog.schemaVersion -ne 2) -or
        $catalog.version -isnot [string] -or $catalog.version -cnotmatch '\A[0-9]+\.[0-9]+\.[0-9]+\z' -or
        $catalog.reviewed -isnot [string] -or $catalog.entries -isnot [array] -or !$catalog.entries.Count) { throw 'Invalid catalog or unsupported schema.' }
    $null=[datetime]::ParseExact($catalog.reviewed,'yyyy-MM-dd',[cultureinfo]::InvariantCulture)
    $seen=@{}
    foreach ($entry in $catalog.entries) {
        $keys=$entry.PSObject.Properties.Name
        foreach ($key in $keys) {
            if ($key -in 'storageBytes','nominalMillions') {
                if ($entry.$key -isnot [long] -or $entry.$key -lt 1) { throw 'Invalid catalog size.' }
            } elseif ($entry.$key -isnot [string] -or !$entry.$key.Trim() -or $entry.$key -match '\p{Cc}') { throw 'Invalid catalog text.' }
        }
        if (!$entry.id -or !$entry.route -or !$entry.task -or $seen.ContainsKey($entry.id) -or
            $entry.evidence -cnotin 'tested','documented-only') { throw 'Invalid catalog entry.' }
        $seen[$entry.id]=$true
        # Older runtime-only records can describe documentation, never infer a test outcome.
        if ($legacy) {
            if ($entry.evidence -ne 'documented-only' -or 'quality' -in $keys -or 'availability' -in $keys) { throw 'Unsupported legacy evidence.' }
        } elseif (!$entry.name -or !$entry.license -or !$entry.note -or $entry.source -cnotmatch '\Ahttps://(learn\.microsoft\.com|huggingface\.co)/\S+\z' -or
            $entry.quality -cnotin 'failed','not assessed here' -or $entry.availability -cnotin 'unknown','unavailable as-is') {
            throw 'Incomplete catalog evidence.'
        }
        if ($entry.evidence -eq 'tested') {
            if ($entry.architecture -notin 'x64','Arm64','x86' -or $entry.report -cnotmatch '\A(?:docs|examples)/(?:[\w-]+/)*[\w-]+\.md\z') { throw 'Missing test evidence.' }
        } elseif ($entry.architecture -or $entry.report -or $entry.quality -eq 'failed') { throw 'Unsupported test claim.' }
        if (([bool]$entry.storageBytes -ne [bool]$entry.scope) -or ($entry.storageBytes -and $entry.source -cnotmatch '/[a-f0-9]{40}\b') -or
            $entry.nominalMillions -gt 4611686018427) { throw 'Invalid catalog storage or scale.' }
    }
    $catalog
}
try { $catalog=Read-Catalog (Get-Content -LiteralPath "$PSScriptRoot/../models/catalog/catalog.json" -Raw) }
catch { throw 'Restore the reviewed catalog and scripts together.' }
$rows=$catalog.entries
if ($Action -eq 'runtime') {
    $checks=@{
        'Windows ML'='Check target Windows build, provider and exact ONNX operations.'
        'Windows AI APIs'='Check device eligibility and feature availability for this operation.'
        'Windows.Media.SpeechSynthesis'='Check the required voice and language on the target.'
        'ONNX Runtime'='Match native libraries, execution provider and graph operators.'
        'ONNX Runtime GenAI'='Match the GenAI build, export configuration and tokenizer.'
        'Foundry Local'='Verify the model revision and hosting mode. SDK 2.5.0 supports in-process hosting; zero-network startup remains unverified.'
        'llama.cpp'='Match GGUF revision, backend, context budget and chat template.'
        'whisper.cpp'='Match the engine, model format, language and audio input.'
        'Transformers.js'='Check backend support and stage the tokenizer and processor locally.'
        'ML.NET'='Check the pipeline transforms, tensor shapes and native dependencies.'
        'Azure Translator container'='Review container terms, language pairs and connectivity requirements.'
    }
    $routes=@(foreach ($group in ($rows | Group-Object route | Sort-Object Name)) {
        $check=$checks[$group.Name]
        if (!$check) { $check='Identify an approved engine and validate the exact export and operation.' }
        $examples=@(foreach ($row in $group.Group) {
            [ordered]@{id=$row.id;task=$row.task;evidence=$row.evidence;architecture=$row.architecture;report=$row.report;
                quality=($row.quality ?? 'not assessed here');availability=($row.availability ?? 'unknown')}
        })
        [ordered]@{route=$group.Name;check=$check;examples=$examples}
    })
    $note='Catalog routes only, not installed runtimes. Evidence describes prior examples only, not route qualification. Runtime readiness unknown.'
    if ($Json) {
        [ordered]@{schema='winai-runtime-1';command='runtime list';catalog=$catalog.version;reviewed=$catalog.reviewed;
            readiness='unknown';note=$note;routes=$routes} | ConvertTo-Json -Depth 6 -Compress
    } else {
        "Catalog $($catalog.version) | reviewed $($catalog.reviewed) | $note"
        foreach ($route in $routes) {
            "$($route.route): $($route.check)"
            foreach ($example in $route.examples) {
                $scope=if ($example.report) { " | $($example.architecture) fixture: $($example.report)" }
                if ($example.quality -eq 'failed') { $scope+=' | prior quality gate FAILED' }
                "  $($example.id) ($($example.task)): $($example.evidence)$scope | availability: $($example.availability)"
            }
        }
    }
    exit 0
}
if ($Task -in 'chat','summarize','extraction') {
    if ($Task -eq 'extraction') { 'Prefer an exact parser for structured fields. Reject unsupported values and invalid citations.' }
    $Task='text'
}
if ($Task -eq 'transcription') { $Task='speech' }
if ($Task -eq 'caption') { $Task='captioning' }
if ($Task -in 'search','knowledge') {
    'Retrieval: compare keywords first. These embedding candidates rank passages; generation requires separate evidence.'
    $Task='embeddings'
}
if ($Task -eq 'vision') { 'Fixed labels only. For descriptions use --task captioning.'; $Task='classification' }
if ($Task) {
    $rows = @($rows | Where-Object task -eq $Task)
    if (!$rows.Count) { Reject ('Choose a task: ' + (($catalog.entries.task | Sort-Object -Unique) -join ', ')) }
}
if ($Provider -and $Provider -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9 ._+-]{0,63}\z') { Reject 'Use a short provider name.' }
if ($Architecture -and $Architecture -notin 'x64','arm64','x86') { Reject 'Use x64, Arm64 or x86.' }
if ($Memory -and $Memory -notmatch '\A[1-9][0-9]{0,5}GB\z') { Reject 'Use a positive whole GB budget, for example 8GB.' }
if ($Action -in 'compare','info') {
    if ($Model -notin $rows.id) { Reject 'Choose a listed model ID from search.' }
    $selected = @($rows | Where-Object id -eq $Model)
    if ($Action -eq 'compare') {
        if ($Other -notin $rows.id -or $Other -eq $Model) { Reject 'Choose a second, different model ID.' }
        $selected += @($rows | Where-Object id -eq $Other)
    } elseif ($Other) { Reject 'Use compare for two IDs.' }
    $rows = $selected
} elseif ($Model -or $Other) { Reject 'Use info or compare for model IDs.' }

"Catalog $($catalog.version) | reviewed $($catalog.reviewed) | local metadata only; no readiness checks."
'Keep a working incumbent. Routes are review options, not compatibility or redistribution approval.'
if ($Provider) {
    "Requested provider: $Provider. Keep this provider; verify the exact export and operation. No automatic switch."
    $rows = @($rows | Where-Object route -eq $Provider)
    if (!$rows.Count) {
        'No matching route recorded. Check your provider documentation; absence here does not imply incompatibility.'
        exit 0
    }
}
if ($Architecture) { "Target: $Architecture. Tests on other architectures do not qualify this target." }
if ($Offline) { 'Offline required: verify staged assets, licenses and a disconnected cold start. No entry is certified offline.' }
if ($Memory) {
    $budget = [long]($Memory -replace 'GB$','') * 1000000000
    "Memory budget: $Memory (decimal). Peak fit unknown; measure with workload and runtime overhead."
}
if ($Action -eq 'providers') {
    foreach ($group in ($rows | Group-Object route | Sort-Object Name)) {
        "$($group.Name): $($group.Group.id -join ', ')"
    }
    'See docs/providers.md for additional runtime paths including Ollama, LM Studio and llama.cpp.'
    exit 0
}
if ($Action -eq 'recommend') {
    'Evaluate these candidates against the incumbent using the same inputs. Check task quality, latency and peak memory before changing anything.'
    'Review order only, not a fallback chain. Availability unknown is not a pass. No automatic fallback.'
    # Neither a fixture architecture nor a hypothetical FP16 size qualifies the actual export.
    $rows = $rows | Sort-Object @{Expression={
        if ($_.quality -eq 'failed') { 2 }
        elseif ($_.availability -eq 'unavailable as-is') { 1 }
        else { 0 }
    }}, id
}
if ($Action -eq 'compare' -and $rows[0].task -ne $rows[1].task) { 'Different tasks: these candidates are not substitutes.' }
foreach ($row in $rows) {
    $arch = if ($row.architecture) { $row.architecture } else { 'unverified' }
    $status = "$($row.evidence); architecture: $arch"
    if ($row.quality -eq 'failed') { $status+='; prior quality gate FAILED' }
    else { $status+='; quality: not assessed here' }
    $status+="; availability: $($row.availability)"
    if ($Architecture -and $Architecture -ne $arch) { $status += "; untested on $Architecture" }
    "$($row.id) | $($row.task) | $($row.name) | $($row.route) | $status"
    if ($Action -eq 'search' -and !$Memory) { continue }
    $storage = if ($row.storageBytes) { "$($row.storageBytes) bytes ($($row.scope))" } else { 'unknown' }
    "  Storage: $storage. Peak memory: unknown."
    if ($row.nominalMillions) {
        $bytes = [long]$row.nominalMillions * 2000000
        $scenario = "  Estimated FP16 weights only: $bytes bytes (nominal scale, not export size or a bound on peak RAM)."
        if ($Memory -and $bytes -gt $budget) { $scenario += ' Exceeds budget in this scenario.' }
        $scenario
    } elseif ($Memory) { '  FP16 estimate unknown: no nominal parameter count.' }
    if ($row.memoryNote) { "  $($row.memoryNote)" }
    "  License: $($row.license). $($row.note)"
    "  Source: $($row.source)"
    if ($row.report) { "  Prior test: $($row.report)" }
    if ($Action -eq 'info') {
        if ($row.id -in 'minilm','mobilenetv2') { "  Graph only: ./winai models verify --model $($row.id) --path FILE. Runtime readiness unknown." }
        else { '  No single-file verification for this ID. See ./winai models list for supported pins.' }
    }
}
exit 0
