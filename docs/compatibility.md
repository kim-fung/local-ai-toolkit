# Compatibility by evidence level

## Support matrix

**Main path:** find a model saved by Ollama, LM Studio or Foundry Local on Windows x64, create a .NET app for it, and check that it runs. The PowerShell demo and .NET keyword search need no model. Treat everything else as an experiment with its own evidence below.

Two small Windows x64 CPU checks inform this preview:

- [Node search](../examples/node-semantic/README.md): MiniLM alone matched 5 of 10 synthetic labels. Exact identifier constraints plus MiniLM matched 9. Both returned a location for a price question. Ask for a specific supported field or show the source for review.
- [Meeting Notes](../examples/meeting-assistant/README.md): Whisper tiny.en made 5 word errors across 63 reference words from one synthetic voice. Four involved number formatting; one changed a name. Verify names, dates and quantities before acting on a transcript. This sample gives no accuracy estimate for real meetings.

**Source beta: `1.0.0-beta.6`.** Start with the [product map](product-map.md). Historical observations are scoped to the tested revision. Check `./lait --version` and the commit before comparing results.

| Route | Preview scope | Evidence limit |
|---|---|---|
| [Checkout CLI](cli.md) | Windows, PowerShell 7.4+, trusted checkout. Start with `./lait setup` or `./local-ai-toolkit setup`. | Windows x64 local checks, not a global installation or cross-platform guarantee. |
| [Find a model and create an app](cli.md#create-an-app-for-a-model-you-have) | Models saved by Ollama, LM Studio, Foundry Local and Hugging Face. Apps for the first three | **Observed** 31 December 2026 on Windows x64, CPU: found a Foundry Local model, created and built its app, and got a reply and a summary with Qwen3.5 2B. **Observed** the same day with Qwen2.5 1.5B in Ollama 0.40.26 and LM Studio's background app 0.1.6: found the model, created and built the app, and got a reply and a summary. With a renamed copy standing in for a second version of the model, the app chose the right one. It also summarized the 20 test notes in LM Studio, and 16 passed the text checks. Nobody read those summaries, so that is not a quality score. The LM Studio desktop app was not tested |
| [Existing app search](integration.md) | .NET and Node adapter preview, reviewed write and undo | Disposable consumers ran before, during and after integration. Your caller, access controls and corpus still need tests. |
| [MCP server](../mcp/README.md) | 14 read-only tools for coding agents, over standard input and output | **Observed** in one GitHub Copilot CLI session. Claude Code, Codex and other clients are untested. |
| [`lait` as a .NET tool](compiled-cli.md#install-as-a-net-tool) | A package you build yourself | Packed, installed into a temporary folder and ran seven commands on Windows x64. Not on NuGet.org. |
| [Runtime and model status](catalog.md) | Catalog routes plus explicit local checks of five pinned files | Passing hashes do not establish runtime availability, execution, accuracy or accelerator placement. |
| [Reusable readers and caption previews](components.md) | .NET 11 and Node source examples with synthetic failure and recovery checks | The application owns current access, cancellation and display. No installed library, automatic provider or live caption server is required. |
| [Other new projects](starters.md) | WinUI, .NET and Electron starters | Windows x64 WinUI and console samples ran. Electron logic ran in Node; the packaged window and live service remain unverified. |
| [Agent skills](install.md) | Project-local folders or the documented plugin route | Two CLI hosts exercised parts of discovery. A listing does not prove activation, complete files or correct advice. See host rows below. |
| [App examples](../examples/local-ai-explorer/README.md) | Selected Windows x64 development runs with local inputs | No blanket installed, disconnected, Arm64, GPU or NPU qualification. Verify each model and device separately. |
| [Sample measurements](../examples/performance-dashboard/README.md) | Historical measurements, not supported configurations | Both tested text models scored 4/12. Text and caption quality gates failed despite successful execution. |

For an unlisted combination, treat support as **unverified**. Use [target qualification](target-qualification.md) to record the exact operation and environment rather than extending a neighboring result.

Versions identify the observed setup or an explicitly labeled target. No minimum version, installed app certification or accelerator coverage follows from these checks.

**Observed** means a real host or runtime performed the named operation. **Compiled** means the source built against cached references. **Simulated** means a double or fictional input exercised the workflow. **Guide only** means the target still needs a trial. Read each label against its specific operation.

## Can my agent read the skill?

| Host | Project parent | Evidence and next check |
|---|---|---|
| OpenCode 2.6.6 | `.opencode/skills/` | **Observed** managed install, discovery, manual replacement and restoration, nine guide reads and managed removal. Current prompt activation remains unverified. |
| GitHub Copilot CLI 1.0.114-0 and 1.0.126 | `.github/skills/` | **Observed** project catalog changes and temporary plugin mount/removal (1.0.114-0). **Observed** once per prompt on 1.0.126, 22 December 2026: a search request loaded `local-ai-toolkit` and its selection guide, a CPU or NPU question loaded `local-ai-toolkit-verify`, a provider switch question loaded `local-ai-toolkit-migrate` and its guides, and an unrelated request loaded none. No prompt named a skill. Managed update, rollback and uninstall also worked, and uninstall refused an edited skill. |
| VS Code Copilot, Visual Studio Copilot, GitHub cloud agent | `.github/skills/` | **Guide only**. Confirm the active harness or evaluated revision. Test desktop behavior on the target machine. |
| Claude Code / Codex | `.claude/skills/` / `.agents/skills/` respectively | **Guide only**. Confirm the selected source and request the skill explicitly. |

Both [Windows CLI trials](maintainers/host-lifecycle.md) used PowerShell 7.6.11. Both clients still listed an incomplete skill. [Verify the folder](install.md#project-local-folders) before relying on a catalog result. Versions for untested hosts remain open.

## Will my app run?

| Platform and example | Strongest evidence per operation | Still to verify |
|---|---|---|
| Windows x64 · [Local AI Explorer](../examples/local-ai-explorer/README.md) | **Observed** native WinUI app with isolated Qwen, MiniLM, MobileNet and ViT-GPT-2 workers | Installed delivery, OCR eligibility, assistive technology and target performance |
| Windows x64 · [Explorer's Foundry Local pages and ZIP](../examples/local-ai-explorer/README.md#native-smoke-checks) | **Observed** 23 December 2026: summary, chat, cancel and catalog lookup with Qwen3.5 2B, from the build and from an unzipped copy on the same PC. MobileNet and ViT-GPT-2 ran on three pictures that come with Windows, with sensible results on one. On 31 December 2026 the page checks passed again in builds for .NET 10 and .NET 11, and in a ZIP with .NET 10, without a real model. **Simulated:** downloads, offline lookup, worker crashes and a GPU | Real downloads in the app, picture quality beyond three images, GPU and NPU, a PC without .NET and screen readers |
| Windows x64 · [generated projects](starters.md) | **Observed** WinUI window and .NET console with model-free examples. Electron logic verified in Node. | Actual Electron window and optional live Ollama requests |
| Windows x64 · [Office guide](../examples/winui-local-ai/README.md) | **Observed** unpackaged WinUI 3, local keyword mode, optional MiniLM ranking and cancellation. App-local Windows App SDK components with installed .NET 11. | Clean installation, other architectures, accessibility and device placement |
| Windows x64 · [Knowledge Explorer](../examples/knowledge-explorer/README.md) | **Observed** WPF MiniLM and Qwen3 extractive answer with source span | Questions beyond supported templates, conflicting sources and visual review |
| Windows x64 · [Knowledge Assistant](../examples/knowledge-assistant/README.md) | **Observed** native window test with made-up files, by keyword and again with cached MiniLM and Qwen, 23 December 2026 | Your own documents, quality beyond the test questions, accessibility and installed delivery |
| Windows x64 · [Direct GenAI](../examples/genai-direct/README.md) | **Observed** Qwen3 1.7B exact copy through GenAI 0.20.0 and ORT 1.32.0 | Manager activation, task quality and device placement |
| Windows x64 · [Captioning](../examples/local-caption/README.md) | **Observed** quantized ViT-GPT2 described two synthetic images and added an unsupported detail | Caption accuracy and installed delivery |
| Windows x64 · [Chat console](../examples/chat-console/README.md) | **Observed** llama.cpp b9000 streaming Qwen2.5; **simulated** other adapters | Live LM Studio and Ollama, service trust and disconnected behavior |
| Windows x64 · [cached Qwen](../examples/cached-qwen/README.md) | **Observed** direct C# execution of three pinned CPU exports via ORT 1.28.3 on synthetic strings, with a case-sensitive copy miss on Small. | Product SDK integration, full tokenizer/template parity, quality, network behavior and device traces |
| Windows x64 · [document search](../examples/document-search/README.md) | **Observed** two MiniLM exports, incremental rebuild, search from the active pair and rollback against synthetic current permissions. | Independent calibration and corpus quality, authenticated multi-user access and power-loss recovery |
| Windows x64 · [pretrained models](../examples/pretrained/README.md) | **Observed** MobileNetV2 and FP32/AVX2 MiniLM, using ORT 1.28.3 from Windows ML 2.5.96. Synthetic images, notices and queries. | Real-world quality, disconnected deployment, provider/device traces and wider architecture support |
| Windows x64 · [Windows ML hardware choice](../examples/windows-ml-providers/README.md) | **Observed** CPU run, CPU fallback with no NPU or GPU, and recovery after DirectML crashed on a software adapter (2.5.96) | Installing missing hardware support and larger models |
| Windows Arm64 · [Windows ML hardware choice](../examples/windows-ml-providers/README.md#what-was-tested) | **Observed** 31 December 2026 on a Snapdragon X2 Elite: native Arm64 build, and a tiny model that ran entirely on the NPU and entirely on the GPU | Installing missing hardware support, larger models, speed and other devices |
| Windows x64 · [Windows ML](../examples/windows-ml-smoke/README.md) | **Observed** Add, RGB MatMul and locally trained Gemm synthetic graphs with cached Windows ML 2.5.96 (ONNX Runtime 1.28.3), .NET SDK 11.0.101 | Your graph, installed dependencies, placement and latency. The guide's 2.6.93 / 1.30.1 pairing needs separate testing. |
| Windows · [text recognition, image descriptions and text generation](../examples/windows-ai-operations/README.md) | **Compiled** against Windows App SDK AI 2.7.0 and Windows SDK .NET 10.0.26100.87 with assembly warnings; **simulated** 107 checks. Missing package identity confirmed on the test runner. | Rebuild against resolved packages and check [installed eligibility and real outputs](windows-api-qualification.md). |
| Windows x64 · [Foundry Local starter](../examples/foundry-local-starter/README.md) | **Observed** CPU summaries. On [20 made-up notes](../examples/foundry-local-starter/README.md#test-a-model-on-20-tricky-notes) Qwen3.5 2B was fully right on 16 and Qwen2.5 0.5B on 6. Model download and cancellation. [Summaries with outbound traffic blocked](../examples/foundry-local-starter/README.md#what-was-tested) for its two programs, using a cached model | Longer text, independent review of the results, a fully disconnected PC, zero network attempts, GPU and NPU |
| Windows x64 · [Foundry Local app from `lait new summarize`](../templates/foundry/README.md) | **Observed** on CPU with Qwen3.5 2B, 23 December 2026: [19 of 20 short notes](../templates/foundry/README.md#what-was-tested) passed text checks, longer notes, chat, six document questions, and size and license before download. The model list came from the live catalog on 30 December 2026. The same adapter was added to an existing .NET app, which built and answered. Long summaries still contained mistakes | Independent review and other models |
| Windows Arm64 · [Foundry Local app from `lait new summarize`](../templates/foundry/README.md#on-a-snapdragon-pc) | **Observed** 31 December 2026, beta 5 on a Snapdragon X2 Elite: native Arm64 build, NPU setup, 11 NPU models listed, and summaries and chat with Qwen2.5 1.5B on the NPU. NPU use reached 94%. It got 9 of 20 notes right, against 15 for Qwen3.5 2B on the CPU. With Wi-Fi off, beta 5 could not find the downloaded NPU model. The beta 6 code ran it on the NPU in the same test | Other NPU models and devices, Foundry Local on a GPU, and independent review |
| Windows x64 · [Foundry Local notes](../examples/foundry-local-notes/README.md) | **Simulated** 62 workflow checks. [Full locked restore and build](foundry-build.md) against Microsoft.AI.Foundry.Local 2.5.0; loaded and released five native libraries. **Observed, connected:** registration and CPU runs with three cached Qwen models; [only the 2B model passed the fact checks](../examples/foundry-local-notes/README.md#observed-run-22-december-2026), on two sample notes. | Disconnected operation, quality beyond two notes and other models |
| Windows x64 · [MobileNet CPU comparison](windows-runtime-compare.md) | **Observed** direct ORT inference using two distributions; 3,000 matching logits across three fixtures | Dynamic provider discovery, accelerator behavior and general accuracy |
| Windows x64 · [search integration](integration.md) | **Observed** original, integrated and restored Node and .NET sample consumers; separate MiniLM test using the added C# adapter | Existing app-specific caller, permissions, labels and deployed performance |
| Windows · [local search](../examples/local-search/README.md) | **Observed** Node lexical ranking, persisted synthetic snapshots and in-memory association model. **Simulated** reader identities and access changes. | Real corpus quality, durable access authority and erasure policy |
| Windows x64 and Arm64 · [fleet rollout](../examples/deployment-preflight/README.md) | **Simulated** manifest checks for both architectures | Load and roll back each actual build on its target. |
| Windows · [Electron captions](../examples/electron-image-service/README.md) | **Observed** Node 26.15.1 child processes on Windows; **simulated** Windows and macOS selection, IPC host and inference | Packaged Electron, native modules and model on each OS. No macOS execution observed. |

## Where does my framework fit?

The [installed framework recipes](frameworks.md) are guidance. The [Knowledge Explorer](../examples/knowledge-explorer/README.md) ran in WPF with MiniLM; [Receipt Review](../examples/receipt-review/README.md) ran in manual mode because the test process lacked package identity. Both ran from build output. Framework version ranges remain unqualified. Start with the check closest to your process boundary:

| Framework | First installed check |
|---|---|
| [WPF](frameworks.md#wpf) | Verify identity in the OCR process; the [session checks](../examples/desktop-ocr/README.md) omit the WPF host. |
| [WinUI 3](frameworks.md#winui-3), [WinForms](frameworks.md#winforms) | Close a window or form during work and check late callbacks. |
| [.NET MAUI](frameworks.md#net-maui) | Launch a second target without Windows dependencies. |
| [Electron](frameworks.md#electron), [Tauri 2](frameworks.md#tauri-2) | Check packaged worker or sidecar and caller authorization. |
| [Flutter desktop](frameworks.md#flutter-desktop), [Python](frameworks.md#python), [native C++](frameworks.md#native-c) | Check plugin registration, deployed interpreter imports or DLL architecture respectively. |

If a check fails, use the [diagnostic workbook](troubleshooting.md). Keep the app build, model revision and target alongside each result.
