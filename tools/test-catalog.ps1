#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$data = Get-Content -Raw -LiteralPath "$root/models/catalog/catalog.json" | ConvertFrom-Json
if ($data.schemaVersion -ne 2 -or $data.version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid catalog version' }
$ids = @{}
foreach ($entry in $data.entries) {
    if (!$entry.id -or $ids.ContainsKey($entry.id)) { throw 'Missing or duplicate ID' }
    $ids[$entry.id] = $true
    if (($entry.quality -eq 'failed') -ne ($entry.id -in 'qwen3-4b-gguf','vit-gpt2-ort')) { throw "Review recorded failures: $($entry.id)" }
    if (!$entry.name -or !$entry.route -or !$entry.license -or !$entry.note -or
        $entry.source -notmatch '^https://(learn.microsoft.com|huggingface.co)/' -or
        $entry.evidence -notin 'documented-only','tested') { throw "Incomplete: $($entry.id)" }
    if ($entry.storageBytes -and (!$entry.scope -or $entry.storageBytes -lt 1 -or $entry.source -notmatch '/[a-f0-9]{40}\b')) {
        throw "Unpinned storage: $($entry.id)"
    }
    if ($entry.evidence -eq 'tested' -and (!$entry.architecture -or !$entry.report -or !(Test-Path "$root/$($entry.report)" -PathType Leaf))) {
        throw "Missing test scope: $($entry.id)"
    }
    foreach ($path in [regex]::Matches("$($entry.report) $($entry.scope)",'\b(?:docs|examples)/[\w./-]+\.md\b')) {
        if (!(Test-Path -LiteralPath "$root/$($path.Value)" -PathType Leaf)) { throw "Dangling catalog reference: $($path.Value)" }
    }
}
foreach ($task in 'text','embeddings','classification','captioning','ocr','detection','speech','tts','translation','rerank') {
    if ($task -notin $data.entries.task) { throw "Missing task: $task" }
}
function Check([hashtable]$Options, [string[]]$Expected, [string]$Absent, [int]$Code=0) {
    $previous = [Console]::Error
    try {
        if ($Code) { [Console]::SetError([IO.TextWriter]::Null) }
        $result = (& "$PSScriptRoot/catalog.ps1" @Options) -join "`n"
    } finally { [Console]::SetError($previous) }
    if ($LASTEXITCODE -ne $Code) { throw "Unexpected exit $LASTEXITCODE for $($Options.Action)" }
    foreach ($text in $Expected) { if (!$result.Contains($text)) { throw "Missing '$text': $result" } }
    if ($Absent -and $result.Contains($Absent)) { throw "Unexpected '$Absent': $result" }
}
Check @{Action='search';Task='text'} @('Phi','Qwen','Gemma','Llama','SmolLM') 'MiniLM'
Check @{Action='recommend';Task='chat';Provider='llama.cpp';Memory='4GB'} @('Failed strict note quality','Exceeds budget','491400032 bytes') 'Foundry Local'
Check @{Action='info';Model='vit-gpt2-ort'} @('244535005 bytes','1/2 single captions','held image pairs','local-caption')
foreach ($id in 'qwen2.5-0.5b','smollm2-135m','vit-gpt2') {
    $fields=($data.entries | Where-Object id -eq $id).PSObject.Properties.Name
    if ('storageBytes' -in $fields -or 'scope' -in $fields) { throw "Storage needs a reproducible inventory: $id" }
    Check @{Action='info';Model=$id} @('Storage: unknown. Peak memory: unknown.')
}
foreach ($task in 'search','knowledge') { Check @{Action='recommend';Task=$task} @('compare keywords','minilm','embeddings') }
Check @{Action='search';Task='vision'} @('Fixed labels only','mobilenetv2')
Check @{Action='info';Model='minilm'} @('90405214 bytes','Peak memory: unknown','tested; architecture: x64','Apache-2.0','Prior test:','models verify --model minilm --path FILE')
Check @{Action='info';Model='mobilenetv2'} @('models verify --model mobilenetv2 --path FILE')
Check @{Action='info';Model='whisper-tiny-en'} @('No single-file verification')
Check @{Action='recommend';Task='text';Memory='8GB';Offline=$true} @('Estimated FP16','Exceeds budget','disconnected cold start','Keep a working incumbent')
Check @{Action='recommend';Task='embeddings';Architecture='Arm64'} @('untested on Arm64','multilingual-e5','bge-large')
Check @{Action='recommend';Task='text';Provider='ONNX Runtime GenAI'} @('availability: unavailable as-is','Missing genai_config.json','No automatic fallback') 'llama.cpp'
Check @{Action='recommend';Task='chat';Provider='llama.cpp';Memory='4GB'} @('2497280256 bytes','8000000000 bytes','not export size or a bound on peak RAM','Exceeds budget in this scenario.')
Check @{Action='recommend';Task='speech';Memory='4GB'} @('FP16 estimate unknown','availability: unknown','quality: not assessed here') 'Exceeds budget'
foreach ($target in 'x64','Arm64') {
    $order=& "$PSScriptRoot/catalog.ps1" -Action recommend -Task text -Memory 4GB -Architecture $target |
        Where-Object { $_ -match ' \| text \|' } | ForEach-Object { ($_ -split ' ')[0] }
    if (($order -join ',') -ne 'gemma-3-12b,llama-3.2-1b,phi-4-mini,qwen2.5-0.5b,qwen2.5-0.5b-gguf,smollm2-135m,qwen3-4b-gguf') {
        throw "Unexpected review order: $order"
    }
}
Check @{Action='recommend';Provider='Ollama'} @('Requested provider: Ollama','No matching route') 'Foundry Local'
Check @{Action='providers';Provider='Foundry Local';Task='speech'} @('Foundry Local: whisper') 'phi-4-mini'
Check @{Action='recommend';Task='transcription';Provider='whisper.cpp'} @('whisper-tiny-en','77704715','Synthetic English') 'Foundry Local'
Check @{Action='recommend';Task='extraction'} @('exact parser','prior quality gate FAILED')
Check @{Action='search';Task='caption'} @('prior quality gate FAILED')
Check @{Action='compare';Model='minilm';Other='mobilenetv2'} @('Different tasks','90405214','13964571')
Check @{Action='search';Memory='0GB'} -Code 2
Check @{Action='search';Architecture='other'} -Code 2
Check @{Action='search';Task='*'} -Code 2
Check @{Action='info';Model='../'} -Code 2
Check @{Action='compare';Model='minilm'} -Code 2
Check @{Action='providers';Provider="bad`nname"} -Code 2
Check @{Action='runtime'} @('not installed runtimes','Runtime readiness unknown','prior quality gate FAILED','documented-only','x64 fixture:','Windows ML: Check')
Check @{Action='runtime'} @('SDK 2.5.0 supports in-process hosting','zero-network startup remains unverified') 'approved service'
Check @{Action='runtime';Task='text'} -Code 2
Check @{Action='runtime';Offline=$true} -Code 2
Check @{Action='providers';Json=$true} -Code 2
$lines=@(& "$PSScriptRoot/catalog.ps1" -Action runtime -Json)
if ($LASTEXITCODE -or $lines.Count -ne 1 -or $lines[0] -match '[a-z]:\\|\\\\') { throw 'Invalid runtime output' }
$guide=$lines[0] | ConvertFrom-Json
if ($guide.schema -cne 'winai-runtime-1' -or $guide.readiness -cne 'unknown' -or $guide.catalog -ne $data.version -or
    $guide.routes.Count -ne @($data.entries.route | Sort-Object -Unique).Count -or $guide.routes.examples.Count -ne $ids.Count) { throw 'Incomplete runtime guide' }
foreach ($entry in $data.entries) {
    $route=$guide.routes | Where-Object route -eq $entry.route
    $example=$route.examples | Where-Object id -eq $entry.id
    if (!$route.check -or $example.task -ne $entry.task -or $example.evidence -ne $entry.evidence -or
        $example.architecture -ne $entry.architecture -or $example.report -ne $entry.report -or
        $example.quality -cne $entry.quality -or $example.availability -cne $entry.availability) { throw "Incorrect evidence: $($entry.id)" }
}
$scratch=Join-Path ([IO.Path]::GetTempPath()) "catalog-$([guid]::NewGuid())"
try {
    New-Item -ItemType Directory -Path "$scratch/tools","$scratch/models/catalog" | Out-Null
    Copy-Item -LiteralPath "$PSScriptRoot/catalog.ps1" -Destination "$scratch/tools"
    $file="$scratch/models/catalog/catalog.json"
    $fixture=($data | ConvertTo-Json -Depth 5 -Compress).Replace('qwen3-4b-gguf','a-fixture')
    [IO.File]::WriteAllText($file,$fixture)
    $review=& "$scratch/tools/catalog.ps1" -Action recommend -Provider llama.cpp
    if (($review -join "`n") -notmatch '(?s)qwen2.5-0.5b-gguf \|.*a-fixture \|[^\n]+prior quality gate FAILED') { throw 'Failure did not follow evidence.' }
    foreach ($bad in @(
        $fixture.Replace('"schemaVersion":2','"schemaVersion":1,"schemaVersion":2'),
        $fixture.Replace('"quality":"failed"','"quality":"not assessed here","qu\u0061lity":"failed"'),
        $fixture.Replace('"quality":"failed"','"Quality":"failed","quality":"failed"'),
        $fixture.Replace('"quality":"failed",',''),
        $fixture.Replace('"failed"','"passed"'),
        $fixture.Replace('"not assessed here"','"failed"'),
        $fixture.Replace('"unknown"','["unknown"]'),
        $fixture.Replace('"unavailable as-is"','"ready"'),
        $fixture.Replace('"x64"','" "'),
        $fixture.Replace('"examples/larger-model/README.md"','null'),
        $fixture.Replace('"nominalMillions":500','"nominalMillions":"500"'),
        $fixture.Replace('491400032','-1'),
        $fixture.Replace('a-fixture','MINILM'))) {
        if ($bad -ceq $fixture) { throw 'Fixture mutation failed.' }
        [IO.File]::WriteAllText($file,$bad)
        foreach ($action in 'runtime','recommend') {
            try { & "$scratch/tools/catalog.ps1" -Action $action | Out-Null }
            catch { if ($_.Exception.Message -eq 'Restore the reviewed catalog and scripts together.') { continue }; throw }
            throw "Accepted invalid $action metadata."
        }
    }
} finally { if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force } }
"Catalog checks passed: $($ids.Count) entries."
exit 0
