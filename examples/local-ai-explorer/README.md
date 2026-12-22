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

- **Chat:** **First sentence only** extracts through the first `.`, `?` or `!` without inference. **Send to Qwen** starts one independent request. The last ten exchanges are visible but are not fed back into the model. Use short English prompts, printable ASCII and line breaks, up to 360 characters. The complete formatted prompt must fit 192 tokens. The greedy decoder requires a stop before the 64-token cap and printable single-line output. A draft is provisional: only a successful worker exit commits a reply. Unsupported input, output or an incomplete generation can fail. Allow up to 120 seconds including staging; generation itself is bounded to 90 seconds.
- **Knowledge:** paste up to 8,192 characters and choose **Use text**, or enter an absolute fixed-drive path and choose **Import file**. One nonempty UTF-8 `.txt` or `.md` file, at most 256 KiB; no network, linked or offline files. Loading replaces the in-memory source. Editing the draft alone does not replace it. **Delete session copy** clears draft, source, query and quotes, never the original. Keyword matching counts distinct case-insensitive substring terms. **Run MiniLM** sends only the query and current passages to the local worker (up to 128 passages, 45 seconds). The narrow English tokenizer can reject unsupported characters or words. Punctuation is normalized for scoring, not for display. Results are up to ten verbatim passages with file name and line; the 0.30 similarity floor is not a confidence guarantee.
- **Vision:** choose one of two generated 224 × 224 RGB drawings. The red-pixel fraction needs no model. **Classify** runs MobileNetV2 for five ImageNet labels. **Caption** runs ViT–GPT-2 with a 24-step bound. Each has a 60-second worker limit. Scores are not accuracy; captions may invent details. No camera, image import or screen capture. **No OCR:** [Windows.Media.Ocr requires package identity](https://learn.microsoft.com/uwp/api/windows.media.ocr); this process has none. A caption mentioning a sign is not a transcription.
- **Models:** **Check local files** reads and hashes only the pinned model sets (60-second limit), without copying or loading them. A timestamped file result and last task outcome are separate. Missing, inaccessible or mismatched assets are not repaired. A matching hash does not prove available memory, runtime compatibility or a successful run. Select a row to open its task, not to start it. Recheck after local changes.
- **Performance** shows the most recent 20 attempts including failures and cancellations. Wall time includes startup and cleanup. Qwen's first-token and generation times exclude staging. **Privacy & settings → Manual tools only** disables model actions and file verification for this session. Use Tab and arrow keys, Enter/Space on buttons, or Alt access keys for pages and **Cancel**.

Keyword search ranks whole source lines by distinct matching terms. Each citation shows up to 220 characters around the first hit on that line. Only MiniLM splits the source into passages before searching.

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

The default covers navigation, rejected and successful imports, cross-boundary keyword matches, citations after render, deletion, no-match, manual extraction, pixel changes, cancellation, stale drafts, clearing and settings. It also runs a synthetic PowerShell worker that exits unsuccessfully without cleaning its fixture and tests a locked-file warning. These checks require PowerShell 7 in its standard location but no models. The optional run also exercises MiniLM cancellation/retry, Qwen draft delivery and final output, classification, captioning and asset checks. [Smoke.cs](Smoke.cs) writes app-content-only PNGs beside `Explorer.exe` and a stage/type in `failure.txt` on failure. Check timestamps; captures are overwritten on later runs. These tests do not validate accessibility with assistive technology, high-contrast rendering, keyboard-only operation or model quality on personal data.
