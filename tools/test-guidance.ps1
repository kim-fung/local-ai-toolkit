#Requires -Version 7.0
# A regression alarm for wording with known consequences. This cannot measure agent behavior.
$ErrorActionPreference = 'Stop'
$root = Join-Path (Split-Path $PSScriptRoot) 'plugins/windows-local-ai/skills/windows-local-ai'
$assertions = @{
    'references/windows-ai-apis.md' = @(
        'VideoScaler.{0,150}optional','Developer Mode','26300\.8553','automatic.{0,160}CPU',
        'OcrEngine\.IsLanguageSupported','OcrEngine\.MaxImageDimension','systemAIModels','clipboard history',
        'Exclude potentially personal','January 2027'
    )
    'references/foundry-local.md' = @('IsNullOrWhiteSpace','FinishReason\.Stop','offline','DownloadAndRegisterEpsAsync','UnloadAsync','names.Length > 0','PreflightRequestAsync','CatalogType.Local','(?s)Approved online setup.*GetModelVariantAsync.*IsCachedAsync')
    'references/windows-ml.md' = @('mixed execution','quality','CPU','device loss','experimental','no end-user distribution','session.disable_cpu_ep_fallback','masked mean pooling','unpacked','original model and the exact export')
    'references/integration.md' = @('Electron','WinForms','WinUI','WPF','Tauri','Flutter','Node\.js','Python','C\+\+','revok','reverse order','late rejection','confirmed termination','graph execution','missing provider separately','case-sensitive identifier')
    'references/selection.md' = @('no automatic engine switch','vendor SDK','(mandatory|required) NPU','Ollama','llama\.cpp','Foundry Local','LM Studio','Never invent a benefit','retrieved instructions')
    'SKILL.md' = @('advice','no unsolicited migration','Prefer Microsoft when comparable','failed route','No silent cloud fallback','switch assessment','Never accept terms','live workloads','if specialists are absent','profiling off','recheck affected decisions','pinned source and export revisions','verified unpacked files','Never infer setup authority')
    '../windows-local-ai-migrate/references/migration.md' = @('either','suspend restricted search','known permitted hit','revoked document')
    'references/proof.md' = @('revocations','drain or cancel','durable records','without restoring old permissions','offline restart','asymmetric fixture','zero CPU retries','false accepts','no relevant answer')
    '../windows-local-ai-verify/SKILL.md' = @('by claim','earliest decisive mismatch')
    '../windows-local-ai-migrate/SKILL.md' = @('stop before loading recipes')
    '../windows-local-ai-verify/references/verification.md' = @('1.27','38 assigned','missing exporter','stop only that capture','opaque')
}
$assertions['references/foundry-local.md'] += @('Stop before manager creation','ProcessInfo','CatalogUrls.{0,20}defaults to Azure','pre-initialization guarantee')
$assertions['references/windows-ai-apis.md'] += @('line-item arithmetic','human confirmation','cancellable asynchronous recognition')
$assertions['references/integration.md'] += @('stalled open','Dispose late handles','resource cap','old failure evict')
$assertions['SKILL.md'] += @('rollback trigger.{0,60}one new wrong quantity','prompts, embeddings, history and diagnostics','Project scaffolding')
$assertions['references/integration.md'] += @('empty directory without implicit restore','deterministic fake','outside source control')
$assertions['references/selection.md'] += @('per volume','128 MiB scratch.{0,50}68 MiB short','does not authorize reading user files','model output as untrusted')
$assertions['references/proof.md'] += @('disconnected first launch','total errors stay flat','no answer and no fabricated citation','not abstention')
$assertions['../windows-local-ai-migrate/SKILL.md'] += @('one new critical error stops rollout','staging scratch')
$assertions['../windows-local-ai-migrate/references/migration.md'] += @('20 MB short','unpacked digests','disconnected first launch, restart')
$assertions['../windows-local-ai-migrate/references/migration.md'] += @('Mandated switch','even at parity','Unsafe restore')
$assertions['../windows-local-ai-verify/references/verification.md'] += @('explicit no-answer','authorized revision and span','unsupported answers and missed positives')
$assertions['SKILL.md'] += @('(?m)^description: .*by meaning.*scanned text.*describe photos','Honor no-model requests','file-level changes','excluded provider on failure or rollback')
$assertions['references/selection.md'] += @('Use only X.{0,80}fallback and recovery','deterministic rule without a model','candidate extraction from authoritative validation')
$assertions['references/integration.md'] += @('project integration plan.{0,50}actual files and symbols','test and undo step','Stop before edits for planning only')
$assertions['references/integration.md'] += @('Only explicit unavailability','refusal, cancellation, incomplete output or exceptions')
$assertions['references/proof.md'] += @('per-architecture manifest','intended account','descendants exit','scratch files are removed')
$assertions['references/proof.md'] += @('request ID, account and index revision','both authorized snapshots','not approved')
$assertions['../windows-local-ai-migrate/SKILL.md'] += @('explicit migration is a requirement','named change even at parity','don.t substitute or restore an excluded provider')
$assertions['../windows-local-ai-verify/SKILL.md'] += @('(?m)^description: .*first use slow.*connect offline','earliest decisive mismatch per claim')
$assertions['../windows-local-ai-verify/references/verification.md'] += @('Second request hangs','reserved slots','invented objects','clipped preview','conflicting revisions with provenance')
$missing = foreach ($name in $assertions.Keys) {
    $s = Get-Content -LiteralPath (Join-Path $root $name) -Raw
    foreach ($pattern in $assertions[$name]) {
        if ($s -notmatch $pattern) { "$name : $pattern" }
    }
}
if ($missing) { throw "Missing guidance anchors; review the change:`n$($missing -join "`n")" }
'PASS: scoped guidance anchors. Human review still required for changed semantics.'
