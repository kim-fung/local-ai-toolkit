#Requires -Version 7.0
# Loaded by winai.ps1 only after literal command and option parsing.
function Show-Recommendation([string]$Goal, [string]$Provider) {
    $routes=[ordered]@{
        chat='Try Foundry Local if a cached catalog model meets the language, memory and offline requirements. For pinned GGUF weights compare llama.cpp. If neither works, offer saved replies.'
        search='Measure keyword search first. For semantic matches, try Windows ML with a compatible ONNX encoder or direct ONNX Runtime. Check recall on labeled queries and retain keyword search on failure.'
        knowledge='Check retrieval before generation. Try Windows ML for a compatible ONNX encoder and Foundry Local for a cached chat model. Compare a direct ONNX Runtime encoder and llama.cpp. Return sources alone when generation is unavailable; abstain without evidence.'
        vision='For fixed labels, try Windows ML with a validated ONNX classifier or direct ONNX Runtime. For captions, check Windows AI APIs image description eligibility. Offer manual descriptions if unavailable.'
        ocr='Check Windows AI APIs text recognition for the target device and script. Compare classic Windows OCR or Tesseract with installed language data. Send uncertain fields for manual review.'
        speech='For transcription, check Foundry Local for a compatible cached speech model and binding. Compare whisper.cpp on representative audio. Allow manual transcripts if language or timing checks fail.'
        onnx='Try Windows ML if the graph, operators and deployment fit. Compare direct ONNX Runtime on CPU against reference outputs. If CPU is disallowed and required placement fails, disable the feature.'
    }
    if (!$Goal) {
        'Choose a goal: ' + ($routes.Keys -join ', ')
        try { $Goal=Read-Host 'Goal (Enter to exit)' }
        catch { Reject-Usage 'Use recommend -Goal <name> in noninteractive mode' }
        if (!$Goal) { return }
    }
    if (!$routes.Contains($Goal)) { Reject-Usage 'Unknown recommendation goal' }
    if ($Provider) {
        if ($Provider -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9 ._+-]{0,63}\z') { Reject-Usage 'Use a short provider name' }
        "Start with ${Provider} for ${Goal}. Verify the exact operation and offline behavior. If it fails, keep the requirement and ask before switching."
        'Alternatives for comparison only:'
    } else {
        'Keep an existing implementation if it meets the requirements. Otherwise:'
    }
    $routes[$Goal]
    if ($routes[$Goal] -match 'Foundry Local' -or $Provider -match 'Foundry') {
        'Zero network attempts required? Stop before Foundry Local 2.5.0 manager creation. Cached files do not qualify startup. See docs/foundry-build.md.'
    }
    'Next: ./winai readiness. Confirm model rights, quality and latency on each target. No checks performed.'
}

function Show-Readiness([switch]$Inspect) {
    'Confirm the target Windows build, app architecture, runtime and model files. Test offline first use, accuracy, actual device placement and fallback separately.'
    if (!$Inspect) {
        'NOT CHECKED: readiness -Inspect reads local inventory, SDK and package caches and compiles guide fragments in temporary storage. No inference.'
        return
    }
    $root=Split-Path $PSScriptRoot
    & "$root/plugins/windows-local-ai/skills/windows-local-ai/scripts/inspect-windows.ps1" -Inspect
    if ($LASTEXITCODE) { return }
    'SDK check: compilation alone cannot establish runtime readiness.'
    & "$root/tools/test-windows-bindings.ps1" -Inspect
}

function Show-ReportInstructions {
    'Redacted report template (fill in manually; no data collected):'
    'Goal and target group | model and runtime revision | checks passed, failed or skipped | aggregate quality and latency | fallback | remaining blockers'
    'Omit names, paths, device IDs, secrets, prompts, documents and raw logs. Mark unmeasured results unknown. Review before sharing.'
}
