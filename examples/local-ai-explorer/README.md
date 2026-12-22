# Local AI Explorer

Open an unpackaged WinUI 3 workbench for short prompts, cited text search and synthetic images. Start on **Home → Explore the log → Find keywords**. The ferry time comes from line 2 of the sample, not a model. No model files are required for the manual tools.

## Build and open

Use a trusted writable checkout on fixed, unlinked Windows x64 storage. This example targets Windows SDK 10.0.26100.0 and expects PowerShell 7, x64 .NET SDK **11.0.101** and .NET **11.0.1**. Windows App SDK files are app-local; .NET is framework-dependent. Keep the Release directory and surrounding checkout together. This is not an installer or a standalone distribution.

The eight approved archives in [feed.csv](../winui-local-ai/feed.csv) must already be in `examples/winui-local-ai/.local/feed`. See [the sibling project's offline staging instructions](../winui-local-ai/README.md) if the approved packages are already cached. Stop if any are missing. The build checks sizes, SHA-256 and signatures with offline revocation, restores against the lock and that feed only, and uses a private `.local/packages` cache. It does not perform an online audit or install tools.

From PowerShell at the checkout root, build in a separate process, then launch **only after success**:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/build.ps1
& ./examples/local-ai-explorer/bin/Release/net11.0-windows10.0.26100.0/Explorer.exe
```

The repository launcher for the existing build is `./winai examples run explorer --run-local`. Launching the window does not consent to inference. Review local build output before running it.

## Choose what runs

- **Chat:** **First sentence only** extracts through the first `.`, `?` or `!` without inference. **Send to Qwen** compares this baseline with a reply to the same message. The last ten exchanges are visible. By default each request stands alone. **Include recent Qwen exchanges** prefixes the current message with up to two complete, consecutive successful Qwen exchanges (200 characters total for history, 360 combined). This is text context, not separate role tokens. Turning it off excludes context; **Clear conversation** forgets it. Use short English prompts, printable ASCII and line breaks. The complete formatted prompt must fit 192 tokens; disable context or shorten the message if needed. The greedy decoder requires a stop before the 64-token cap and printable single-line output. A draft is provisional: only a successful worker exit commits a reply. Allow up to 120 seconds including staging; generation itself is bounded to 90 seconds.
- **Knowledge:** add up to four session copies, each a paste of up to 8,192 characters (**Use text**), a sample or a fixed-drive path (**Import file**). Imports accept nonempty UTF-8 `.txt` or `.md` files up to 256 KiB; no network, linked or offline files. **Clear collection** clears draft, sources, query and quotes, never originals. Keyword matching counts distinct case-insensitive substring terms across all sources. **Run MiniLM** compares this baseline with a local worker given the query and current passages (up to 128 total, 45 seconds). The narrow English tokenizer can reject unsupported characters or words. Punctuation is normalized for scoring, not for display. Each method shows up to ten verbatim passages with source number, name and line; the 0.30 similarity floor is not a confidence guarantee.
- **Vision:** choose one of two generated 224 × 224 RGB drawings. The red-pixel fraction needs no model. **Classify** runs MobileNetV2 for five ImageNet labels. **Caption** runs ViT–GPT-2 with a 24-step bound. Each has a 60-second worker limit. Scores are not accuracy; captions may invent details. No camera, image import or screen capture. **No OCR:** [Windows.Media.Ocr requires package identity](https://learn.microsoft.com/uwp/api/windows.media.ocr); this process has none. A caption mentioning a sign is not a transcription.
- **Models:** **Check local files** reads and hashes only the pinned model sets (60-second limit), without copying or loading them. A timestamped file result and last task outcome are separate. Missing, inaccessible or mismatched assets are not repaired. A matching hash does not prove available memory, runtime compatibility or a successful run. Select a row to open its task, not to start it. Recheck after local changes.
- **Performance** shows the most recent 20 attempts including failures and cancellations. Wall time includes startup and cleanup. Qwen's first-token and generation times exclude staging. **Privacy & settings → Manual tools only** disables model actions and file verification for this session. Use Tab and arrow keys, Enter/Space on buttons, or Alt access keys for pages and **Cancel**.

Keyword search ranks whole source lines by distinct matching terms. Each citation shows up to 220 characters around the first hit on that line. Only MiniLM splits the source into passages before searching.

**Comparisons** use the same current message, query and collection, or synthetic image. Only Qwen receives optional context. Separate worker times include staging and cleanup; manual timings cover extraction, keyword lookup or drawing and pixel preparation. These tasks do different work. Times are observations, not comparable accuracy scores or reproducible benchmarks. **Models** selects and focuses the corresponding action without performing inference.

## Generate an integration guide

Open **Developer** (Alt+D), choose a framework, task and runtime, then review the Markdown preview. The build embeds specific source and test files from the trusted [starter templates](../../templates/inputs.json). Rebuild after changing them. Choose **Built-in rules** for offline checks or **Ollama** to include optional local-only integration instructions. Explorer does not contact that service. Unsupported combinations clear the preview and disable saving. The ONNX workers used by Explorer are not CLI starters.

**Save guide** writes the preview, not an executable project. Use its [CLI commands](../../docs/starters.md) separately to preview and generate the complete starter with the chosen capability. Review prerequisites and code before applying or running anything. **Performance → Save report** writes only the displayed activity (attempt times, task labels, outcomes, timings and counts), not prompts, replies, queries, paths, citations or filenames.

Both exports require an explicit new absolute `.md` path under an existing private, unsynced, unlinked fixed-drive folder. Keep other writers out during export. The app cannot detect every sync service or prevent concurrent folder replacement. It does not create directories, overwrite files, remember preferences across launches or remove exports on clear. Interrupted writes can leave incomplete files. Clear session data before handing over the window.

## Local boundary and prerequisites for model runs

No automatic model discovery, acquisition, cloud fallback, service or account. Each model button authorizes one local operation. Use only approved existing assets and review the linked manifests and license terms. The optional model paths expect `%ProgramFiles%\PowerShell\7\pwsh.exe`, the SDK/runtime above in `%ProgramFiles%\dotnet`, and the cached managed/native DLLs pinned by [ort-runtime.ps1](../ort-runtime.ps1) under `%USERPROFILE%\.nuget\packages` (Microsoft.Windows.AI.MachineLearning 2.5.96 and System.Numerics.Tensors 9.0.0). Workers use ONNX Runtime 1.28.3 CPU and disable ORT telemetry.

| Task | Existing files | Worker sources |
| --- | --- | --- |
| Qwen3 1.7B | `%USERPROFILE%\.foundry\cache\models\Microsoft\qwen3-1.7b-generic-cpu-2\v2`, [Medium pins](../cached-qwen/pins.psd1); allow space for a full copy plus at least 128 MiB | [answer.ps1](answer.ps1), [Chat.cs](Workers/Chat.cs), [Tokenizer.cs](../cached-qwen/Tokenizer.cs), [Generate.cs](../cached-qwen/Generate.cs) |
| MiniLM | `%TEMP%\windows-local-ai\models` with `minilm.onnx` and `vocab.txt` from [assets.json](../pretrained/assets.json) | [semantic.ps1](semantic.ps1), [Worker.cs](../knowledge-explorer/Worker.cs), [Retrieval.cs](../pretrained/Retrieval.cs) |
| MobileNetV2 | Same evaluation folder with `mobilenetv2-12.onnx` and `synset.txt` | [vision.ps1](vision.ps1), [Classify.cs](Workers/Classify.cs), [Vision.cs](../pretrained/Vision.cs) |
| ViT–GPT-2 | `examples/local-caption/.assets` with all six [caption pins](../local-caption/assets.ps1) | [caption.ps1](caption.ps1), [Describe.cs](Workers/Describe.cs), [Caption.cs](../local-caption/Caption.cs) |

[readiness.ps1](readiness.ps1) checks model files. [infer.ps1](infer.ps1) stages the search and vision workers. [Drawing.cs](Drawing.cs) supplies identical synthetic pixels to preview and inference. [Library.cs](../knowledge-explorer/Library.cs) validates imports and splits passages. [Semantic.cs](Semantic.cs) exchanges bounded responses over local pipes after attaching a [kill-on-close job](../knowledge-explorer/WorkerJob.cs). This is process lifetime isolation, not a security sandbox. Trust the checkout, caches and inputs; do not use secrets or rely on protection against concurrent tampering.

One operation runs at a time. **Cancel**, switching pages or closing stops the request; **Clear session** also discards session data. Wait for cleanup before retrying. Late drafts and results are rejected. Normal use does not save prompts, queries, source text, replies or activity to project files. Session clearing is not secure memory erasure. Workers copy verified assets and compile inside ignored `.local/run-*` folders. Abrupt exit can leave copies; inspect abandoned folders with the app closed. There is no automatic cleanup of unrelated files.

[WorkerScratch.cs](WorkerScratch.cs) checks only the current request's generated directory after success, worker failure or crash, timeout and cancellation. Closing during a request asks the worker to stop and waits for cleanup. If retries fail, the result is discarded and a warning remains visible across navigation and session clearing. A pending close is deferred so you can read the warning. Close all Explorer example instances before inspecting `examples/local-ai-explorer/.local/run-*`; do not remove active, linked or unidentified directories. A forced app termination or power loss can prevent cleanup and notification.

## Native smoke checks

Build first. Run on an interactive Windows desktop. Both commands open and close a test window using **synthetic inputs only**. The second explicitly opts into model file checks and all four local workers.

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -RunLocal
```

The default covers eight pages, supported and unsupported starter previews, synthetic guide/report exports and overwrite refusal, rejected and successful imports, multi-source and cross-boundary keyword matches, citations after render, deletion, no-match, manual extraction, pixel changes, cancellation, stale drafts, clearing and settings. It also runs a synthetic PowerShell worker that exits unsuccessfully without cleaning its fixture and tests a locked-file warning. These checks require PowerShell 7 in its standard location but no models. The optional run also exercises MiniLM cancellation/retry, Qwen draft delivery, a bounded follow-up, classification, captioning and asset checks. [Smoke.cs](Smoke.cs) writes app-content-only PNGs beside `Explorer.exe` and a stage/type in `failure.txt` on failure. Check timestamps; captures are overwritten on later runs. These tests do not validate accessibility with assistive technology, high-contrast rendering, keyboard-only operation or model quality on personal data.
