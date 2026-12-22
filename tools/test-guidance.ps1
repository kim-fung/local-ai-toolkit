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
$assertions['references/integration.md'] += @('stalled open','Dispose late handles','resource cap','old failure evict')
$missing = foreach ($name in $assertions.Keys) {
    $s = Get-Content -LiteralPath (Join-Path $root $name) -Raw
    foreach ($pattern in $assertions[$name]) {
        if ($s -notmatch $pattern) { "$name : $pattern" }
    }
}
if ($missing) { throw "Missing guidance anchors; review the change:`n$($missing -join "`n")" }
'PASS: scoped guidance anchors. Human review still required for changed semantics.'
