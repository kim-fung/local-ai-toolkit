#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$data = Get-Content -Raw -LiteralPath "$root/models/catalog/catalog.json" | ConvertFrom-Json
if ($data.schemaVersion -ne 1 -or $data.version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid catalog version' }
$ids = @{}
foreach ($entry in $data.entries) {
    if (!$entry.id -or $ids.ContainsKey($entry.id)) { throw 'Missing or duplicate ID' }
    $ids[$entry.id] = $true
    if (!$entry.name -or !$entry.route -or !$entry.license -or !$entry.note -or
        $entry.source -notmatch '^https://(learn.microsoft.com|huggingface.co)/' -or
        $entry.evidence -notin 'documented-only','tested') { throw "Incomplete: $($entry.id)" }
    if ($entry.storageBytes -and (!$entry.scope -or $entry.storageBytes -lt 1 -or $entry.source -notmatch '/[a-f0-9]{40}\b')) {
        throw "Unpinned storage: $($entry.id)"
    }
    if ($entry.evidence -eq 'tested' -and (!$entry.architecture -or !$entry.report -or !(Test-Path "$root/$($entry.report)" -PathType Leaf))) {
        throw "Missing test scope: $($entry.id)"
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
foreach ($task in 'search','knowledge') { Check @{Action='recommend';Task=$task} @('compare keywords','minilm','embeddings') }
Check @{Action='search';Task='vision'} @('Fixed labels only','mobilenetv2')
Check @{Action='info';Model='minilm'} @('90405214 bytes','Peak memory: unknown','tested; architecture: x64','Apache-2.0','Prior test:','models verify --model minilm --path FILE')
Check @{Action='info';Model='mobilenetv2'} @('models verify --model mobilenetv2 --path FILE')
Check @{Action='info';Model='whisper-tiny-en'} @('No single-file verification')
Check @{Action='recommend';Task='text';Memory='8GB';Offline=$true} @('Estimated FP16','Exceeds budget','disconnected cold start','Keep a working incumbent')
Check @{Action='recommend';Task='embeddings';Architecture='Arm64'} @('untested on Arm64','multilingual-e5','bge-large')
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
        ($example.quality -eq 'failed') -ne ($entry.id -in 'qwen3-4b-gguf','vit-gpt2-ort')) { throw "Incorrect evidence: $($entry.id)" }
}
"Catalog checks passed: $($ids.Count) entries."
exit 0
