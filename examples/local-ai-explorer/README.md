# Local AI Explorer

**Featured example.** See [all examples](../README.md).

Open an unpackaged WinUI 3 workbench for short prompts, cited text search and synthetic images. Start on **Home → Explore the log → Find keywords**. The ferry time comes from line 2 of the sample, not a model. No model files are required for the manual tools.

## Build and open

Use a trusted writable checkout on fixed, unlinked Windows x64 storage. This example targets Windows SDK 10.0.26100.0 and expects PowerShell 7.4+ and the x64 .NET **10** or **11** SDK. It was tested with SDK 10.0.405 and 11.0.101. Windows App SDK files are app-local; .NET is framework-dependent. Keep the Release directory and surrounding checkout together. To run it elsewhere, [make a ZIP](#make-a-zip-to-run-elsewhere).

The eight approved archives in [feed.csv](../winui-local-ai/feed.csv) must be in `examples/winui-local-ai/.local/feed`; [get-feed.ps1](../winui-local-ai/get-feed.ps1) can fetch them from nuget.org. Follow the [offline feed preflight](../winui-local-ai/README.md) to check the folder before building. Stop if any package is missing or fails a check. The build checks sizes, SHA-256 and signatures with offline revocation, restores against the lock and that feed only, and uses a private `.local/packages` cache. It does not perform an online audit or install tools.

From PowerShell at the checkout root, build in a separate process, then launch **only after success**:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/build.ps1
& ./examples/local-ai-explorer/bin/Release/app/Explorer.exe
```

**Foundry Local is optional.** If `examples/foundry-local-notes/.local-deps/feed` holds its packages, the build includes the Foundry Local worker. If not, the build still works and the page says what is missing. To add it, run `build.ps1 -FoundryOnline`, which gets about 270 MB of packages from nuget.org. A lock file for [.NET 10](Workers/Foundry/packages.net10.lock.json) and [.NET 11](Workers/Foundry/packages.lock.json) fixes the content of each one.

The repository launcher for the existing build is `./lait examples run explorer --run-local`. Launching the window does not consent to inference. Review local build output before running it.

## Choose what runs

In **Knowledge**, use **Paste text → Use text** for notes or **Local file path → Import file** for a file. Each leaves the other field alone.

In **Chat**, **Knowledge** and **Performance**, choosing Clear first asks what to do. **Keep** has focus. Choose Keep or switch pages to cancel. Confirm only if you want to discard the listed data, including any draft or path.

- **Chat:** **First sentence only** extracts through the first `.`, `?` or `!` without inference. **Send to Qwen** compares this baseline with a reply to the same message. The last ten exchanges are visible. By default each request stands alone. **Include recent Qwen exchanges** prefixes the current message with up to two complete, consecutive successful Qwen exchanges (200 characters total for history, 360 combined). This is text context, not separate role tokens. Turning it off excludes context; **Clear conversation** forgets it. Use short English prompts, printable ASCII and line breaks. The complete formatted prompt must fit 192 tokens; disable context or shorten the message if needed. The greedy decoder requires a stop before the 64-token cap and printable single-line output. A draft is provisional: only a successful worker exit commits a reply. Allow up to 120 seconds including staging; generation itself is bounded to 90 seconds.
- **Knowledge:** add up to four session copies, each a paste of up to 8,192 characters (**Use text**), a sample or a fixed-drive path (**Import file**). Imports accept nonempty UTF-8 `.txt` or `.md` files up to 256 KiB; no network, linked or offline files. **Clear collection** clears draft, sources, query and quotes, never originals. Keyword matching counts distinct case-insensitive substring terms across all sources. **Run MiniLM** compares this baseline with a local worker given the query and current passages (up to 128 total, 45 seconds). The narrow English tokenizer can reject unsupported characters or words. Punctuation is normalized for scoring, not for display. Each method shows up to ten verbatim passages with source number, name and line; the 0.30 similarity floor is not a confidence guarantee.
- **Foundry Local** (Alt+F): summarize text or chat with a language model already saved on this PC. See [below](#use-a-foundry-local-model).
- **My models** (Alt+M) has three parts. **On this PC:** find the models that Foundry Local, LM Studio, Ollama and Hugging Face have saved on this PC, and get steps and code to use one in your app. See [below](#find-the-models-on-this-pc). **Get a model:** download another Foundry Local model after confirming its size and license. See [below](#get-another-model). **Explorer tools:** check the files that Chat, Knowledge, Vision and Playground need.
- **This PC** (Alt+T): shows the processor, memory, disk space, GPU, NPU and Windows build, and what each means. A separate process lists the hardware, so a driver fault cannot close the window. Software-only display adapters are left out. Nothing is run on the GPU or NPU, so **finding one does not prove a model will work on it**.
- **Vision:** choose one of two generated 224 x 224 RGB drawings, or **Choose a picture** or **Paste picture** for your own. JPEG, PNG, BMP, GIF and WebP work, up to 25 MB and 60 million pixels. Windows decodes the picture inside the app, turns it upright and shrinks the middle square to 224 x 224. The original is only read, never changed or uploaded. The red-pixel fraction needs no model. **Classify** runs MobileNetV2 for five ImageNet labels. **Caption** runs ViT–GPT-2 with a 24-step bound. Each has a 60-second worker limit. Scores are not accuracy; captions may invent details. No camera or screen capture. **No OCR:** [Windows.Media.Ocr requires package identity](https://learn.microsoft.com/uwp/api/windows.media.ocr); this process has none. A caption mentioning a sign is not a transcription.
- **My models › Explorer tools:** **Check local files** reads and hashes only the pinned model sets (60-second limit), without copying or loading them. A timestamped file result and last task outcome are separate. Missing, inaccessible or mismatched assets are not repaired. A matching hash does not prove available memory, runtime compatibility or a successful run. Select a row to open its task, not to start it. Recheck after local changes.
- **Performance** (Alt+P) counts outcomes since the last clear, even after older attempts leave the 20-entry history. Filter by task, then choose an attempt to inspect timing and recovery advice. A new attempt returns the filter to **All tasks**. Opening a manual tool never replays a request. **Clear all activity** resets every task's history and counts, not just the filter.
- Mean and range use completed attempts in the current filter only, never a mix of operations. Chat separates prior-turn counts. Playground separates models, token caps and thread counts. Incomplete attempts still show elapsed time. Wall time includes startup and cleanup. Qwen's first-token and generation times exclude staging. A completed file check does not imply every file passed.
- **Privacy & settings → Manual tools only** disables model actions and file verification for this session. Use Tab and arrow keys, Enter/Space on buttons, or Alt access keys for pages and **Cancel**.

After a failed run, open **My models › Explorer tools** (Alt+M). **Model to review** follows the last model opened or attempted, independently of the catalog filter. Use the arrows to choose another set. Tab to the manual tool and press Enter to open it:

- **Qwen or Qwen2.5:** extract the first sentence in Chat. Playground text stays separate.
- **MiniLM:** search by keyword. With no sources, start from your draft or choose **Load sample**. Search for `departure` and check line 2 for `08:30`.
- **MobileNet or ViT-GPT-2:** inspect the red pixel fraction for the current drawing, not a classification or caption.

The adjacent guide button changes the Developer preview to WinUI with built-in rules for chat, search or vision. It does not save or run code. Return with Alt+M. Review the pin manifest in **Preview acquisition** before retrying a failed file check. Never use a mismatched set. When a set fails verification or the check cannot finish, its catalog row opens the manual tool instead of focusing a model action. Both text models lead to Chat in that case. No text moves between pages. Model buttons still require a separate choice and worker checks.

Keyword search ranks whole source lines by distinct matching terms. Each citation shows up to 220 characters around the first hit on that line. Only MiniLM splits the source into passages before searching.

**Comparisons** use the same current message, query and collection, or synthetic image. Only Qwen receives optional context. Separate worker times include staging and cleanup; manual timings cover extraction, keyword lookup or drawing and pixel preparation. These tasks do different work. Times are observations, not comparable accuracy scores or reproducible benchmarks. Opening a catalog row never performs inference.

## Use a Foundry Local model

1. Open **Foundry Local** and choose **Find my models**. The usual folder is filled in. Change it if yours is elsewhere.
2. Choose a model, then **Summarize text** or **Chat**.
3. Add up to 8,000 characters and run it. You can cancel at any time.

- **Your text stays on this PC.** Starting a model can still contact Microsoft for the model list and send a small usage event.
- **Unfinished answers are thrown away.** An answer cut off at the length limit can lose a "not", so you get a message instead. Your text stays in the box.
- **Long text is summarized in parts** of up to 600 characters, always whole sentences. If one part fails, there is no summary.
- **Check the sentences listed under each summary.** They are copied from your text because they contain words such as "not", "never", "if" or "unless", which small models get wrong. Ones that look changed or missing come first. Numbers, days and months that your text does not have are listed too. This is a simple English word comparison and can miss mistakes.
- Chat also sends up to three earlier messages and answers from the page.

The [worker](Workers/Foundry/Program.cs) is a separate program that ends after each request. It never downloads a model to answer you.

## Find the models on this PC

1. Open **My models** and choose **Find models**. Explorer looks in the usual folders and follows the same settings as [`./lait models installed`](../../docs/cli.md#find-models-already-on-this-pc).
2. Choose **Use in my app** on a model for its next steps. Ollama and LM Studio models come with C# and JavaScript code to copy. That code has been [tested with both apps](../../docs/cli.md#find-models-already-on-this-pc).
3. **Check for duplicates** compares whole files with matching sizes, so it can take minutes. You can cancel.

**Nothing is changed, downloaded or run.** "Should run" means the app that saved the model runs that kind of file. It is not a test. Folder paths are not shown, but model names are, so check a screenshot before sharing it.

## Get another model

In **My models › Get a model**, choose **Look up models**. This asks the Foundry Local catalog, or uses its last saved copy when offline.

Choose one from the list and select **Download…**. Explorer shows the size, license and folder, and starts only after you confirm. It refuses if the license or size is not stated, if the size or license has changed since you looked, or if space is short. The list has text models for the processor only. A cancelled download can leave part of the model in the folder.

Explorer **never deletes models**. **On this PC** explains how to remove one.

## Make a ZIP to run elsewhere

After building, preview and then write an unsigned ZIP outside the checkout:

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/package.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/package.ps1 -Destination C:\work\explorer.zip -Apply
```

The ZIP is about 90 MB and has its own copy of the .NET it was built with, so the other PC needs nothing installed. Unzip it to a folder you can write to and open `Explorer.exe`.

- **It is not signed.** Windows may warn about it or block it.
- **Models are not included.** Foundry Local uses models already saved on that PC.
- **Qwen, MiniLM, MobileNet and ViT-GPT-2 are off** in this copy, because they need the scripts and SDK. Tools without a model still work.
- Review the `licenses` folder before you share it. The script publishes nothing.

## Generate an integration guide

Open **Developer** (Alt+D), choose a framework, task and runtime, then check the prerequisites. Search starters use **Built-in rules** only. Their guides omit shared source excerpts that include model code for other tasks. For WinUI, .NET or Electron, **Copy preview command** copies one dry-run line, such as `./lait new search --framework dotnet`. Run it yourself in PowerShell 7.4+ at the trusted checkout root. It previews a default destination without creating files. Use the full guide to preview your own path before approving any write. Python, TypeScript and C++ examples are standalone snippets, not CLI starters.

Tab to a copy button and press Enter or Space. **Copy guide** copies the full Markdown preview, including separate steps that write files. Review it one line at a time. If copying fails, retry, type the preview line or choose **Save guide**. Changing a selection updates the preview, not the clipboard. Copy again after switching examples. Clearing the session does not clear the clipboard.

The build embeds specific source and test files from the trusted [starter templates](../../templates/inputs.json). Rebuild after changing them. Choose **Built-in rules** for offline checks. For supported tasks other than search, **Ollama** includes optional local-only integration instructions. Explorer does not contact that service. Unsupported combinations clear the preview and disable copying and saving. The ONNX workers used by Explorer are not CLI starters.

**Save guide** writes the preview, not an executable project. Use its [CLI commands](../../docs/starters.md) separately to preview and generate the complete starter with the chosen capability. Review prerequisites and code before applying or running anything.

**Performance → Save report** writes a snapshot of all recent attempts in the selected filter, newest first. The number on Save is the row count. Each row includes its original session-wide attempt number since clearing, local finish time (HH:mm:ss), task, outcome, wall time and any recorded settings, timings and counts (such as prior turns, tokens or characters). Gaps in numbering can reveal other activity. There are no session totals, aggregate summaries, prompts, replies, queries, paths, citations or filenames in the file. Treat it as private. **Clear all activity…** asks before clearing history across filters and does not delete saved reports. **Open Explorer tools** after a file check or model failure opens the latest status without running another check. In manual mode you can review model details but cannot start a file check.

Both exports require an explicit new absolute `.md` path under an existing private, unsynced, unlinked fixed-drive folder. Keep other writers out during export. The app cannot detect every sync service or prevent concurrent folder replacement. It does not create directories, overwrite files, remember preferences across launches or remove exports on clear. Interrupted writes can leave incomplete files. Clear session data before handing over the window.

For **Python**, **TypeScript** and **C++**, select **search → Built-in rules**. These are standalone [case-sensitive search examples](Previews) with positive, missing and blank checks, not generated projects or runtime bindings. The guide gives local execution instructions. TypeScript execution does not check types.

## Playground and storage

**Playground** (Alt+G) runs either Qwen model alone or both in sequence on one standalone prompt. Choosing a template does not overwrite your text until **Replace prompt**. Changing the prompt, target or settings clears the previous comparison, not Performance history. Decoding is greedy. Choose 1, 2 or 4 intra-op CPU threads and a 16, 32 or 64 token cap. As in Chat, reaching the cap discards the unfinished answer. No sampling controls or chat history apply. First token and generation time are measured inside the decoder; the longer worker duration includes staging and cleanup. Counts describe the decoded output tokens and trimmed printable text. Run order and filesystem caching can affect timings. Cancel stops the remaining queue; a completed first response stays visible unless cleared.

**Explorer tools** filters five pinned entries by task. **Check local files** reports logical sizes only for fully verified sets; unknown is not zero. The storage previews describe prerequisites, shared cache risks and the relevant pin manifest. They do not scan unrelated folders, compute freeable space, fetch assets, repair files or remove anything.

## Local boundary and prerequisites for model runs

No automatic model discovery or download, cloud fallback, service or account. Each model button authorizes one local operation. The network is used only by Foundry Local features you start. Use only approved existing assets and review the linked manifests and license terms. The optional model paths expect `%ProgramFiles%\PowerShell\7\pwsh.exe`, .NET SDK 11.0.101 with .NET 11.0.1 in `%ProgramFiles%\dotnet`, even if you built Explorer with .NET 10, and the cached managed/native DLLs pinned by [ort-runtime.ps1](../ort-runtime.ps1) under `%USERPROFILE%\.nuget\packages` (Microsoft.Windows.AI.MachineLearning 2.5.96 and System.Numerics.Tensors 9.0.0). Workers use ONNX Runtime 1.28.3 CPU and disable ORT telemetry.

| Task | Existing files | Worker sources |
| --- | --- | --- |
| Qwen2.5 0.5B | `%USERPROFILE%\.foundry\cache\models\Microsoft\qwen2.5-0.5b-instruct-generic-cpu-4\v4`, [Small pins](../cached-qwen/pins.psd1) including external weights; allow space for a full copy plus 128 MiB | [small.ps1](small.ps1) selects the Small manifest for the same worker as Qwen3 |
| Qwen3 1.7B | `%USERPROFILE%\.foundry\cache\models\Microsoft\qwen3-1.7b-generic-cpu-2\v2`, [Medium pins](../cached-qwen/pins.psd1); allow space for a full copy plus at least 128 MiB | [answer.ps1](answer.ps1), [Chat.cs](Workers/Chat.cs), [Tokenizer.cs](../cached-qwen/Tokenizer.cs), [Generate.cs](../cached-qwen/Generate.cs) |
| MiniLM | `%TEMP%\local-ai-toolkit\models` with `minilm.onnx` and `vocab.txt` from [assets.json](../pretrained/assets.json) | [semantic.ps1](semantic.ps1), [Worker.cs](../knowledge-explorer/Worker.cs), [Retrieval.cs](../pretrained/Retrieval.cs) |
| MobileNetV2 | Same evaluation folder with `mobilenetv2-12.onnx` and `synset.txt` | [vision.ps1](vision.ps1), [Classify.cs](Workers/Classify.cs), [Vision.cs](../pretrained/Vision.cs) |
| ViT–GPT-2 | `examples/local-caption/.assets` with all six [caption pins](../local-caption/assets.ps1) | [caption.ps1](caption.ps1), [Describe.cs](Workers/Describe.cs), [Caption.cs](../local-caption/Caption.cs) |

[readiness.ps1](readiness.ps1) checks model files. [infer.ps1](infer.ps1) stages the search and vision workers. [Drawing.cs](Drawing.cs) or [Pictures.cs](Pictures.cs) supplies the pixels you see, and the workers get those same pixels. [Library.cs](../knowledge-explorer/Library.cs) validates imports and splits passages. [Semantic.cs](Semantic.cs) exchanges bounded responses over local pipes after attaching a [kill-on-close job](../knowledge-explorer/WorkerJob.cs). This is process lifetime isolation, not a security sandbox. Trust the checkout, caches and inputs; do not use secrets or rely on protection against concurrent tampering.

One operation runs at a time. **Cancel** (Alt+X), switching pages or closing stops the request. Late drafts and results are rejected. To discard session data, wait for cleanup, open **Privacy & settings** (Alt+S) and choose **Clear all session data…**. **Keep session** gets focus. Choose it or switch pages to cancel. Confirm to clear all pages without changing manual mode, files or clipboard contents.

Normal use does not save prompts, queries, source text, replies or activity to project files. Session clearing is not secure memory erasure. Workers copy verified assets and compile inside ignored `.local/run-*` folders. Abrupt exit can leave copies; inspect abandoned folders with the app closed. There is no automatic cleanup of unrelated files.

[WorkerScratch.cs](WorkerScratch.cs) checks only the current request's generated directory after success, worker failure or crash, timeout and cancellation. Closing during a request asks the worker to stop and waits for cleanup. If retries fail, the result is discarded and a warning remains visible across navigation and session clearing. A pending close is deferred so you can read the warning. Close all Explorer example instances before inspecting `examples/local-ai-explorer/.local/run-*`; do not remove active, linked or unidentified directories. A forced app termination or power loss can prevent cleanup and notification.

## Native smoke checks

Build first. Run on an interactive Windows desktop. Each command opens and closes a test window using **synthetic inputs only**. The second runs the five pinned model sets, including a two-thread, 16-token comparison on an exact-copy prompt. It lists any set missing from this PC as `SKIPPED, NOT TESTED`; a damaged set still fails. The third runs a Foundry Local model you already have. Foundry Local can update its catalog file in that folder.

```powershell
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -RunLocal
pwsh -NoProfile -File ./examples/local-ai-explorer/test.ps1 -FoundryModel qwen3.5-2b-text-generic-cpu:1
```

Add `-Picture C:\path\photo.jpg` to run both vision models on a picture of yours, `-FoundryCache` for another model folder, or `-App` with a folder to test an unzipped copy.

[SmokePages.cs](SmokePages.cs) checks the four newer features with fakes: empty, busy, cancelled and failed states, cut-off answers, declined, changed and cancelled downloads, unreadable and oversized pictures, a hardware check that stops, and names, keyboard focus and fit at the narrow size. **No test downloads a model.**

Tested on 23 December 2026 on one Windows x64 virtual machine without a GPU or NPU:

| Check | Result |
|---|---|
| Summary, chat and cancel with `qwen3.5-2b-text-generic-cpu:1` | Finished in 11 to 20 s each. A 14-sentence note kept every condition and negative |
| License and size lookup | Worked online. Offline was only simulated |
| Unzipped copy with its own .NET | Passed on the same PC, including the model above. **Not tried on a PC without .NET** |
| All five pinned models on the built-in samples | Ran and passed |
| Three pictures that come with Windows, with MobileNet and ViT-GPT-2 | Ran on all three. A lake view got `lakeside` and "a blue sky is seen over a beach". Two abstract pictures got poor labels, such as `Windsor tie` for folded blue shapes, and vague captions |
| Downloading a model, a real GPU or NPU, the real clipboard | **Not tested** |

The default also covers the original nine pages, storage and playground controls, supported and unsupported starter previews, synthetic guide/report exports and overwrite refusal, rejected and successful imports, multi-source and cross-boundary keyword matches, citations after render, deletion, no-match, manual extraction, pixel changes, cancellation, stale drafts, clearing and settings. It also runs a synthetic PowerShell worker that exits unsuccessfully without cleaning its fixture and tests a locked-file warning. These checks require PowerShell 7.4+ in its standard location but no models. The optional run also exercises MiniLM cancellation/retry, Qwen draft delivery, a bounded follow-up, classification, captioning and asset checks. [Smoke.cs](Smoke.cs) writes app-content-only PNGs beside `Explorer.exe` and a stage/type in `failure.txt` on failure. Check timestamps; captures are overwritten on later runs. These tests do not validate accessibility with assistive technology, high-contrast rendering, keyboard-only operation or model quality on personal data.
