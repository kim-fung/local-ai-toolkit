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
$catalog = Get-Content -LiteralPath "$PSScriptRoot/../models/catalog/catalog.json" -Raw | ConvertFrom-Json
if ($catalog.schemaVersion -ne 1 -or !$catalog.entries) { throw 'Invalid catalog or unsupported schema.' }
$rows = $catalog.entries
$failedQuality='vit-gpt2-ort','qwen3-4b-gguf'
if ($Action -eq 'runtime') {
    if ($catalog.version -isnot [string] -or $catalog.version -cnotmatch '\A\d+\.\d+\.\d+\z' -or
        $catalog.reviewed -isnot [string] -or $catalog.entries -isnot [array]) { throw 'Incomplete runtime catalog.' }
    $null=[datetime]::ParseExact($catalog.reviewed,'yyyy-MM-dd',[cultureinfo]::InvariantCulture)
    $seen=@{}
    foreach ($entry in $rows) {
        foreach ($key in 'id','route','task','evidence') {
            if ($entry.$key -isnot [string] -or !$entry.$key.Trim()) { throw 'Incomplete runtime entry.' }
        }
        if ($seen.ContainsKey($entry.id) -or $entry.evidence -cnotin 'tested','documented-only') { throw 'Invalid runtime entry.' }
        $seen[$entry.id]=$true
        if ($entry.evidence -ceq 'tested' -and ($entry.architecture -isnot [string] -or !$entry.architecture.Trim() -or
            $entry.report -isnot [string] -or !$entry.report.Trim())) { throw 'Missing test evidence.' }
    }
    $checks=@{
        'Windows ML'='Check target Windows build, provider and exact ONNX operations.'
        'Windows AI APIs'='Check device eligibility and feature availability for this operation.'
        'Windows.Media.SpeechSynthesis'='Check the required voice and language on the target.'
        'ONNX Runtime'='Match native libraries, execution provider and graph operators.'
        'ONNX Runtime GenAI'='Match the GenAI build, export configuration and tokenizer.'
        'Foundry Local'='Resolve the alias and verify the approved service and model revision.'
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
            $quality=if ($row.id -in $failedQuality) { 'failed' } else { 'not assessed here' }
            [ordered]@{id=$row.id;task=$row.task;evidence=$row.evidence;architecture=$row.architecture;report=$row.report;quality=$quality}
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
                "  $($example.id) ($($example.task)): $($example.evidence)$scope"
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
    # A run is evidence of execution only; preserve any recorded quality failure.
    $rows = $rows | Sort-Object @{Expression={
        if ($_.id -in $failedQuality) { 3 }
        elseif ($Memory -and [long]$_.nominalMillions * 2000000 -gt $budget) { 2 }
        elseif ($_.architecture -and (!$Architecture -or $_.architecture -eq $Architecture)) { 0 }
        else { 1 }
    }}, id
}
if ($Action -eq 'compare' -and $rows[0].task -ne $rows[1].task) { 'Different tasks: these candidates are not substitutes.' }
foreach ($row in $rows) {
    $arch = if ($row.architecture) { $row.architecture } else { 'unverified' }
    $status = "$($row.evidence); architecture: $arch"
    if ($row.id -in $failedQuality) { $status+='; prior quality gate FAILED' }
    elseif ($row.evidence -eq 'tested') { $status+='; limited fixture evidence only' }
    if ($Architecture -and $Architecture -ne $arch) { $status += "; untested on $Architecture" }
    "$($row.id) | $($row.task) | $($row.name) | $($row.route) | $status"
    if ($Action -eq 'search' -and !$Memory) { continue }
    $storage = if ($row.storageBytes) { "$($row.storageBytes) bytes ($($row.scope))" } else { 'unknown' }
    "  Storage: $storage. Peak memory: unknown."
    if ($row.nominalMillions) {
        $bytes = [long]$row.nominalMillions * 2000000
        $scenario = "  Estimated FP16 weights only: $bytes bytes (nominal scale, not export size or peak RAM)."
        if ($Memory -and $bytes -gt $budget) { $scenario += ' Exceeds budget in this scenario.' }
        $scenario
    }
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
