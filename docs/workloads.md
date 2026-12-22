# Find the right local AI workflow

Use these prompts in a project you own. Add “advice only” for a recommendation without edits. Use synthetic examples and specify whether the app must work on a disconnected first launch. The [provider guide](providers.md) covers same-PC processing, deployment and missing dependencies. The checks below are proposed tests.

## Start with a constraint

| Situation | Example request |
|---|---|
| A field must match exactly | “Find `0042` in exported records. Compare exact lookup with semantic search. Keep leading zeros and explain any need for a model.” |
| An existing app already works offline | “Keep our local OCR engine and compare its language coverage with Windows AI APIs. What happens if a pack is missing?” |
| A classifier ships to managed PCs | “Compare Windows ML and standalone ONNX Runtime for our ONNX graph. List what the offline image needs and how to tell where each operation ran.” |
| The app owns generation | “Compare a Foundry Local model variant with our llama.cpp/GGUF build for summarizing case notes. Include update ownership, cache location and memory checks.” |
| A developer already runs a server | "Use the existing Ollama or LM Studio endpoint only if inference stays on this PC. Plan for a stopped service or missing model. Leave settings unchanged." |
| A web app needs private text classification | "Compare Transformers.js with direct ONNX Runtime Web. Can the installed client classify on first launch offline without WebGPU or a server round trip?" |
| A Python prototype must ship to desktop users | "Compare keeping PyTorch with exporting to ONNX. Show which shapes and near-threshold results would disqualify the export." |
| Hardware differs between sites | "Compare the existing DirectML path with OpenVINO on Intel PCs and the appropriate EP on other targets. Include cold start, partial fallback and driver changes." |
| Generation must use a pinned tokenizer | "Inventory the ONNX Runtime GenAI bundle. How would we detect a mismatched tokenizer or stop condition before rollout?" |

## Define a useful result

| Outcome | Ask the coding agent | What to check before accepting |
|---|---|---|
| Text generation | “Add a local writing assistant. Keep drafts editable and let me cancel.” | Exact model, context budget, output stream, cancellation and no late overwrite. |
| Summarization | “Summarize notes after users disconnect. First-use downloads require approval.” | Cold vs cached launch, preserved dates and negations, fresh sessions and interrupted setup. |
| Embeddings | “Can we replace the encoder without losing our old search index?” | Vector space, model revision, tokenizer, pooling and normalization. Same dimensions alone are insufficient. |
| Semantic search | “Rank local documents without returning revoked content.” | Labeled retrieval quality and authorization age; test deletion, offline expiry, restored indexes and cached answers. |
| Transcription | “Transcribe meetings live in two languages without sending audio off-device.” | Capture boundary, language, timestamps, partial/final text, latency and noisy audio. A remote desktop microphone can cross the boundary. |
| OCR | “Let me copy the text on a receipt. Keep the existing WPF controls.” | Separate word recognition from field extraction; decimal precision, blank input, language readiness, stale results and clipboard sync. |
| Image descriptions | “Describe what a person is doing in a photo for a screen reader.” | Compare similar scenes with different actions. Ask users to assess accuracy and invented details. Preserve authored descriptions. |
| Segmentation | “Select the foreground object from my click.” | Input coordinates after scaling, mask overlap and edge precision. Distinguish an interactive mask from an automatic matte. |
| Image manipulation | “Remove an object locally and let users undo it.” | Mask polarity, unchanged regions, restoration, moderation and channel support. Do not promise secure redaction. |
| Classification | “Tag locally using our existing ONNX classifier.” | Label vocabulary, single vs multiple tags, preprocessing and golden scores on representative inputs. |
| Custom inference | “Our model has dynamic shapes. Can we run every graph operation on the NPU?” | Supported shapes, partition evidence, fused internals and behavior when the NPU disappears. |

## Choose an example by project type

Use the [framework cookbook](frameworks.md) to pick the integration point, reproduce a cancellation race and check the installed package. The table below lists the evidence available here.

| Framework | First place to inspect | Evidence in this repository |
|---|---|---|
| WPF | View commands, dispatcher, Windows target and package identity | [OCR service](../examples/desktop-ocr/README.md), synthetic lifecycle checks. Installed recognition outstanding. |
| WinUI 3 | View model, Windows App SDK bootstrap and manifest | [Windows AI API guide](../plugins/windows-local-ai/skills/windows-local-ai/references/windows-ai-apis.md). No live host. |
| WinForms | Event handler, message loop and native call lifetime | [Integration patterns](../plugins/windows-local-ai/skills/windows-local-ai/references/integration.md). No live host. |
| .NET MAUI | Shared service contract, Windows registration and target-specific dependencies | [MAUI recipe](frameworks.md#net-maui). No live host. |
| .NET console | Provider selection, token lifetime and streaming | [Rollback](../examples/dotnet-local-pipeline/README.md) and [notes](../examples/foundry-local-notes/README.md) with synthetic providers. |
| Electron | Preload bridge, frame authorization, packaging and worker | [Image service](../examples/electron-image-service/README.md) tested in Node with simulated IPC. Native Windows and Mac builds outstanding. |
| Tauri | Rust commands, capabilities, packaged binaries | [Framework seams](../plugins/windows-local-ai/skills/windows-local-ai/references/integration.md). No compiled bridge. |
| Flutter | Dart service, registered plugin and target-specific FFI | Same framework guide. No compiled plugin. |
| React Native Windows | Native module registration and JS instance lifetime | [Photo labeling recipe](frameworks.md#react-native-windows). No compiled module. |
| Avalonia | View-model lifetime, dispatcher and platform-specific service | [Search recipe](frameworks.md#avalonia). No live host. |
| Blazor | Component execution location, prerendering and disposal | [Summary recipe](frameworks.md#blazor). No live host. |
| WebView2 | Document origin, navigation and native message handling | [Image description recipe](frameworks.md#webview2). No live host. |
| Native C++, Node.js or Python | Native libraries, worker ownership and build architecture | [Windows ML](../plugins/windows-local-ai/skills/windows-local-ai/references/windows-ml.md) and [Foundry Local](../plugins/windows-local-ai/skills/windows-local-ai/references/foundry-local.md) include binding-specific limitations. No blanket cross-language support claim. |

## Ask for a report

If the job is model preparation, documentation lookup or package identity rather than app integration, see [which specialist skill to use](landscape-2026.md#which-skill-owns-the-task).

> Show the route and closest alternative, what changed, commands and exit statuses, what the installed app actually returned, requested versus observed hardware, fallback and remaining checks. Redact sensitive details. If evidence is unavailable, give me the smallest next test.

Adding a feature to an existing app still starts with the main skill. “Could this graph qualify for the NPU?” is selection. “Did the installed graph run there?” uses the [verification worksheet](../plugins/windows-local-ai/skills/windows-local-ai-verify/references/verification.md). “Should we change encoders?” is a [migration assessment](../plugins/windows-local-ai/skills/windows-local-ai-migrate/references/migration.md); it does not authorize changes. For rollout examples, read the [worked transitions](../plugins/windows-local-ai/skills/windows-local-ai-migrate/references/transitions.md). Initial reasoning requires no network call.
