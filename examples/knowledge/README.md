# Local AI on Windows: synthetic knowledge console

**Experiment.** See [all examples](../README.md).

Run from the repository root with PowerShell 7. All questions and notices are built in. There is no interactive prompt, file import, persistence, download, network inference or Foundry SDK activation.

```powershell
# Guards only, without inspecting model caches
pwsh -NoProfile -File examples/knowledge/test.ps1
# Opt in to local inference (default Medium; also accepts -Model Small or Hybrid)
pwsh -NoProfile -File examples/knowledge/run.ps1 -RunLocal
pwsh -NoProfile -File examples/knowledge/run.ps1 -RunLocal -Conversation
# Exercise both sequences and check their exact output for the selected variant
pwsh -NoProfile -File examples/knowledge/test.ps1 -RunLocal -Model Medium
```

Requires the Windows x64 [cached Qwen prerequisites and approved model revision](../cached-qwen/README.md), plus `minilm.onnx` and `vocab.txt` matching the [Retrieval pins](../pretrained/assets.json) already under `%TEMP%\local-ai-toolkit\models`. Use only trusted assets you have permission to run. Allow room for both copies, use private local temporary storage and stop other writers. The launcher checks both model sets before and after copying and uses the [existing pinned runtime](../ort-runtime.ps1) with CPU requested. Handled exits remove the scratch directory; hard interruption may leave `local-ai-toolkit\qwen-<guid>` in temporary storage. Never delete the source caches. Exit 0 means the selected checks passed; 1 indicates failure; 2 indicates a blocked run.

## Criteria fixed before inference

Use pinned FP32 MiniLM for cosine retrieval over authorized synthetic notices and cached Qwen (Medium by default) for extractive answers. Use the highest scoring current sentence, minimum cosine 0.45, with an exact subject and attribute match. No fallback to an expected answer. Require a complete Qwen response matching the whole sentence exactly after surrounding whitespace removal. Only the host adds a citation (document, revision, zero-based half-open character range). A positive abstention is a failed check.

| Fixed question | Required answer | Citation |
|---|---|---|
| Where is the garden workshop? | The garden workshop is in Maple Hall. | garden@1:0-37 |
| Where is the music workshop? | The music workshop is in Cedar Hall. | music@1:0-36 |
| When does it start? (following the garden question) | The garden workshop starts at noon. | garden@1:38-73 |

The default run requires both location answers. Garden admission price (unsupported), archive workshop location (denied), and music location after revocation must abstain without generation or citations. Discard a completed result if its revision changes or permission is lost before publication. Reject invented text, extra claims and forged citations. Require recovery on a fresh supported request.

The optional synthetic conversation must resolve the follow-up from a validated garden turn, stream provisional output, discard a request cancelled after its first token, and recover on a new independent music question. A follow-up without valid history must abstain. No cancelled, stale or failed request may supply history or a final answer. Apply the same checks to any selected variant; report misses separately.

## Scope and evidence

Criteria were fixed before inference. The console embeds four sentences from two approved notices using the shared [MiniLM encoder](../pretrained/Retrieval.cs). The archive notice is excluded before embedding. Current permissions and revisions filter rows before scoring and are checked again before publication. Synthetic changes occur synchronously between decoding and publication. Only the previous validated subject resolves “it”; the new question retrieves fresh evidence and decoder state starts empty. This exercises a single-process policy with fixed attributes and no general question understanding. Four separately injected candidate strings test rejection independently of model behavior.

`PROVISIONAL` lines show cumulative matching prefixes without citations. They remain visible after cancellation; never use them as final answers. Cancellation is scripted at a token boundary, and cannot stop a hung native call. A later failure does not erase earlier console output. The experiment does not establish general accuracy, concurrent access safety, device placement or network isolation.

Observed locally: Small, Medium and Hybrid each passed nine knowledge checks (five decoder calls), rejected all four injected candidates and passed seven conversation checks (four decoder calls including cancellation). MiniLM cosine was 0.8342 for garden location, 0.8096 for music location and 0.8041 for garden time. Each compilation emitted CS1701 about the runtime assembly reference (8.0 versus 11.0). These observations apply only to the pinned assets and synthetic fixtures.
