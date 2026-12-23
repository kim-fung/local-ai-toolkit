# Local AI Explorer

Open an unpackaged WinUI 3 workbench for short prompts, cited text search and synthetic images. Start on **Home → Explore the log → Find keywords**. The ferry time comes from line 2 of the sample, not a model. No model files are required for the manual tools.

## Build and open

Use a trusted writable checkout on fixed, unlinked Windows x64 storage. This example targets Windows SDK 10.0.26100.0 and expects PowerShell 7.4+, x64 .NET SDK **11.0.101** and .NET **11.0.1**. Windows App SDK files are app-local; .NET is framework-dependent. Keep the Release directory and surrounding checkout together. This is not an installer or a standalone distribution.

The eight approved archives in [feed.csv](../winui-local-ai/feed.csv) must be in `examples/winui-local-ai/.local/feed`; [get-feed.ps1](../winui-local-ai/get-feed.ps1) can fetch them from nuget.org. Follow the [offline feed preflight](../winui-local-ai/README.md) to check the folder before building. Stop if any package is missing or fails a check. The build checks sizes, SHA-256 and signatures with offline revocation, restores against the lock and that feed only, and uses a private `.local/packages` cache. It does not perform an online audit or install tools.

From PowerShell at the checkout root, build in a separate process, then launch **only after success**:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/build.ps1
& ./examples/local-ai-explorer/bin/Release/net11.0-windows10.0.26100.0/Explorer.exe
```

The repository launcher for the existing build is `./lait examples run explorer --run-local`. Launching the window does not consent to inference. Review local build output before running it.

## Choose what runs

In **Knowledge**, use **Paste text → Use text** for notes or **Local file path → Import file** for a file. Each leaves the other field alone.

In **Chat**, **Knowledge** and **Performance**, choosing Clear first asks what to do. **Keep** has focus. Choose Keep or switch pages to cancel. Confirm only if you want to discard the listed data, including any draft or path.

- **Chat:** **First sentence only** extracts through the first `.`, `?` or `!` without inference. **Send to Qwen** compares this baseline with a reply to the same message. The last ten exchanges are visible. By default each request stands alone. **Include recent Qwen exchanges** prefixes the current message with up to two complete, consecutive successful Qwen exchanges (200 characters total for history, 360 combined). This is text context, not separate role tokens. Turning it off excludes context; **Clear conversation** forgets it. Use short English prompts, printable ASCII and line breaks. The complete formatted prompt must fit 192 tokens; disable context or shorten the message if needed. The greedy decoder requires a stop before the 64-token cap and printable single-line output. A draft is provisional: only a successful worker exit commits a reply. Allow up to 120 seconds including staging; generation itself is bounded to 90 seconds.
- **Knowledge:** add up to four session copies, each a paste of up to 8,192 characters (**Use text**), a sample or a fixed-drive path (**Import file**). Imports accept nonempty UTF-8 `.txt` or `.md` files up to 256 KiB; no network, linked or offline files. **Clear collection** clears draft, sources, query and quotes, never originals. Keyword matching counts distinct case-insensitive substring terms across all sources. **Run MiniLM** compares this baseline with a local worker given the query and current passages (up to 128 total, 45 seconds). The narrow English tokenizer can reject unsupported characters or words. Punctuation is normalized for scoring, not for display. Each method shows up to ten verbatim passages with source number, name and line; the 0.30 similarity floor is not a confidence guarantee.
- **Vision:** choose one of two generated 224 × 224 RGB drawings. The red-pixel fraction needs no model. **Classify** runs MobileNetV2 for five ImageNet labels. **Caption** runs ViT–GPT-2 with a 24-step bound. Each has a 60-second worker limit. Scores are not accuracy; captions may invent details. No camera, image import or screen capture. **No OCR:** [Windows.Media.Ocr requires package identity](https://learn.microsoft.com/uwp/api/windows.media.ocr); this process has none. A caption mentioning a sign is not a transcription.
- **Models:** **Check local files** reads and hashes only the pinned model sets (60-second limit), without copying or loading them. A timestamped file result and last task outcome are separate. Missing, inaccessible or mismatched assets are not repaired. A matching hash does not prove available memory, runtime compatibility or a successful run. Select a row to open its task, not to start it. Recheck after local changes.
- **Performance** (Alt+P) counts outcomes since the last clear, even after older attempts leave the 20-entry history. Filter by task, then choose an attempt to inspect timing and recovery advice. A new attempt returns the filter to **All tasks**. Opening a manual tool never replays a request. **Clear all activity** resets every task's history and counts, not just the filter.
- Mean and range use completed attempts in the current filter only, never a mix of operations. Chat separates prior-turn counts. Playground separates models, token caps and thread counts. Incomplete attempts still show elapsed time. Wall time includes startup and cleanup. Qwen's first-token and generation times exclude staging. A completed file check does not imply every file passed.
- **Privacy & settings → Manual tools only** disables model actions and file verification for this session. Use Tab and arrow keys, Enter/Space on buttons, or Alt access keys for pages and **Cancel**.

After a failed run, open **Models** (Alt+M). **Model to review** follows the last model opened or attempted, independently of the catalog filter. Use the arrows to choose another set. Tab to the manual tool and press Enter to open it:

- **Qwen or Qwen2.5:** extract the first sentence in Chat. Playground text stays separate.
- **MiniLM:** search by keyword. With no sources, start from your draft or choose **Load sample**. Search for `departure` and check line 2 for `08:30`.
- **MobileNet or ViT-GPT-2:** inspect the red pixel fraction for the current drawing, not a classification or caption.

The adjacent guide button changes the Developer preview to WinUI with built-in rules for chat, search or vision. It does not save or run code. Return with Alt+M. Review the pin manifest in **Preview acquisition** before retrying a failed file check. Never use a mismatched set. When a set fails verification or the check cannot finish, its catalog row opens the manual tool instead of focusing a model action. Both text models lead to Chat in that case. No text moves between pages. Model buttons still require a separate choice and worker checks.

Keyword search ranks whole source lines by distinct matching terms. Each citation shows up to 220 characters around the first hit on that line. Only MiniLM splits the source into passages before searching.

**Comparisons** use the same current message, query and collection, or synthetic image. Only Qwen receives optional context. Separate worker times include staging and cleanup; manual timings cover extraction, keyword lookup or drawing and pixel preparation. These tasks do different work. Times are observations, not comparable accuracy scores or reproducible benchmarks. Opening a catalog row never performs inference.

## Generate an integration guide

Open **Developer** (Alt+D), choose a framework, task and runtime, then check the prerequisites. Search starters use **Built-in rules** only. Their guides omit shared source excerpts that include model code for other tasks. For WinUI, .NET or Electron, **Copy preview command** copies one dry-run line, such as `./lait new search --framework dotnet`. Run it yourself in PowerShell 7.4+ at the trusted checkout root. It previews a default destination without creating files. Use the full guide to preview your own path before approving any write. Python, TypeScript and C++ examples are standalone snippets, not CLI starters.

Tab to a copy button and press Enter or Space. **Copy guide** copies the full Markdown preview, including separate steps that write files. Review it one line at a time. If copying fails, retry, type the preview line or choose **Save guide**. Changing a selection updates the preview, not the clipboard. Copy again after switching examples. Clearing the session does not clear the clipboard.

The build embeds specific source and test files from the trusted [starter templates](../../templates/inputs.json). Rebuild after changing them. Choose **Built-in rules** for offline checks. For supported tasks other than search, **Ollama** includes optional local-only integration instructions. Explorer does not contact that service. Unsupported combinations clear the preview and disable copying and saving. The ONNX workers used by Explorer are not CLI starters.

**Save guide** writes the preview, not an executable project. Use its [CLI commands](../../docs/starters.md) separately to preview and generate the complete starter with the chosen capability. Review prerequisites and code before applying or running anything.

**Performance → Save report** writes a snapshot of all recent attempts in the selected filter, newest first. The number on Save is the row count. Each row includes its original session-wide attempt number since clearing, local finish time (HH:mm:ss), task, outcome, wall time and any recorded settings, timings and counts (such as prior turns, tokens or characters). Gaps in numbering can reveal other activity. There are no session totals, aggregate summaries, prompts, replies, queries, paths, citations or filenames in the file. Treat it as private. **Clear all activity…** asks before clearing history across filters and does not delete saved reports. **Open Models** after a file check or model failure opens the latest status without running another check. In manual mode you can review model details but cannot start a file check.

Both exports require an explicit new absolute `.md` path under an existing private, unsynced, unlinked fixed-drive folder. Keep other writers out during export. The app cannot detect every sync service or prevent concurrent folder replacement. It does not create directories, overwrite files, remember preferences across launches or remove exports on clear. Interrupted writes can leave incomplete files. Clear session data before handing over the window.

For **Python**, **TypeScript** and **C++**, select **search → Built-in rules**. These are standalone [case-sensitive search examples](Previews) with positive, missing and blank checks, not generated projects or runtime bindings. The guide gives local execution instructions. TypeScript execution does not check types.

## Playground and storage

**Playground** (Alt+G) runs either Qwen model alone or both in sequence on one standalone prompt. Choosing a template does not overwrite your text until **Replace prompt**. Changing the prompt, target or settings clears the previous comparison, not Performance history. Decoding is greedy. Choose 1, 2 or 4 intra-op CPU threads and a 16, 32 or 64 token cap. As in Chat, reaching the cap discards the unfinished answer. No sampling controls or chat history apply. First token and generation time are measured inside the decoder; the longer worker duration includes staging and cleanup. Counts describe the decoded output tokens and trimmed printable text. Run order and filesystem caching can affect timings. Cancel stops the remaining queue; a completed first response stays visible unless cleared.

**Models** filters five pinned entries by task. **Check local files** reports logical sizes only for fully verified sets; unknown is not zero. The storage previews describe prerequisites, shared cache risks and the relevant pin manifest. They do not scan unrelated folders, compute freeable space, fetch assets, repair files or remove anything.

## Local boundary and prerequisites for model runs

No automatic model discovery, acquisition, cloud fallback, service or account. Each model button authorizes one local operation. Use only approved existing assets and review the linked manifests and license terms. The optional model paths expect `%ProgramFiles%\PowerShell\7\pwsh.exe`, the SDK/runtime above in `%ProgramFiles%\dotnet`, and the cached managed/native DLLs pinned by [ort-runtime.ps1](../ort-runtime.ps1) under `%USERPROFILE%\.nuget\packages` (Microsoft.Windows.AI.MachineLearning 2.5.96 and System.Numerics.Tensors 9.0.0). Workers use ONNX Runtime 1.28.3 CPU and disable ORT telemetry.

| Task | Existing files | Worker sources |
| --- | --- | --- |
| Qwen2.5 0.5B | `%USERPROFILE%\.foundry\cache\models\Microsoft\qwen2.5-0.5b-instruct-generic-cpu-4\v4`, [Small pins](../cached-qwen/pins.psd1) including external weights; allow space for a full copy plus 128 MiB | [small.ps1](small.ps1) selects the Small manifest for the same worker as Qwen3 |
| Qwen3 1.7B | `%USERPROFILE%\.foundry\cache\models\Microsoft\qwen3-1.7b-generic-cpu-2\v2`, [Medium pins](../cached-qwen/pins.psd1); allow space for a full copy plus at least 128 MiB | [answer.ps1](answer.ps1), [Chat.cs](Workers/Chat.cs), [Tokenizer.cs](../cached-qwen/Tokenizer.cs), [Generate.cs](../cached-qwen/Generate.cs) |
| MiniLM | `%TEMP%\local-ai-toolkit\models` with `minilm.onnx` and `vocab.txt` from [assets.json](../pretrained/assets.json) | [semantic.ps1](semantic.ps1), [Worker.cs](../knowledge-explorer/Worker.cs), [Retrieval.cs](../pretrained/Retrieval.cs) |
| MobileNetV2 | Same evaluation folder with `mobilenetv2-12.onnx` and `synset.txt` | [vision.ps1](vision.ps1), [Classify.cs](Workers/Classify.cs), [Vision.cs](../pretrained/Vision.cs) |
| ViT–GPT-2 | `examples/local-caption/.assets` with all six [caption pins](../local-caption/assets.ps1) | [caption.ps1](caption.ps1), [Describe.cs](Workers/Describe.cs), [Caption.cs](../local-caption/Caption.cs) |

[readiness.ps1](readiness.ps1) checks model files. [infer.ps1](infer.ps1) stages the search and vision workers. [Drawing.cs](Drawing.cs) supplies identical synthetic pixels to preview and inference. [Library.cs](../knowledge-explorer/Library.cs) validates imports and splits passages. [Semantic.cs](Semantic.cs) exchanges bounded responses over local pipes after attaching a [kill-on-close job](../knowledge-explorer/WorkerJob.cs). This is process lifetime isolation, not a security sandbox. Trust the checkout, caches and inputs; do not use secrets or rely on protection against concurrent tampering.

One operation runs at a time. **Cancel** (Alt+X), switching pages or closing stops the request. Late drafts and results are rejected. To discard session data, wait for cleanup, open **Privacy & settings** (Alt+S) and choose **Clear all session data…**. **Keep session** gets focus. Choose it or switch pages to cancel. Confirm to clear all pages without changing manual mode, files or clipboard contents.

Normal use does not save prompts, queries, source text, replies or activity to project files. Session clearing is not secure memory erasure. Workers copy verified assets and compile inside ignored `.local/run-*` folders. Abrupt exit can leave copies; inspect abandoned folders with the app closed. There is no automatic cleanup of unrelated files.

[WorkerScratch.cs](WorkerScratch.cs) checks only the current request's generated directory after success, worker failure or crash, timeout and cancellation. Closing during a request asks the worker to stop and waits for cleanup. If retries fail, the result is discarded and a warning remains visible across navigation and session clearing. A pending close is deferred so you can read the warning. Close all Explorer example instances before inspecting `examples/local-ai-explorer/.local/run-*`; do not remove active, linked or unidentified directories. A forced app termination or power loss can prevent cleanup and notification.

## Native smoke checks

Build first. Run on an interactive Windows desktop. Both commands open and close a test window using **synthetic inputs only**. The second explicitly opts into all five model sets, including a two-thread, 16-token comparison on an exact-copy prompt.

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -RunLocal
```

The default covers nine pages, storage and playground controls, supported and unsupported starter previews, synthetic guide/report exports and overwrite refusal, rejected and successful imports, multi-source and cross-boundary keyword matches, citations after render, deletion, no-match, manual extraction, pixel changes, cancellation, stale drafts, clearing and settings. It also runs a synthetic PowerShell worker that exits unsuccessfully without cleaning its fixture and tests a locked-file warning. These checks require PowerShell 7.4+ in its standard location but no models. The optional run also exercises MiniLM cancellation/retry, Qwen draft delivery, a bounded follow-up, classification, captioning and asset checks. [Smoke.cs](Smoke.cs) writes app-content-only PNGs beside `Explorer.exe` and a stage/type in `failure.txt` on failure. Check timestamps; captures are overwritten on later runs. These tests do not validate accessibility with assistive technology, high-contrast rendering, keyboard-only operation or model quality on personal data.
