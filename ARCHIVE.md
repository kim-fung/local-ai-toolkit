# Archived examples and guides

We removed these to keep the project small and easy to follow. They are not updated any more, but nothing is lost: each link opens the last copy, in the public beta 6 version.

To run one, use that version in a separate folder, because these examples share files with each other:

```powershell
git clone --branch v1.0.0-beta.6 https://github.com/kim-fung/local-ai-toolkit.git local-ai-toolkit-beta6
```

Looking for something current? See the [examples](examples/README.md).

## Apps

| Example | What it does |
|---|---|
| [Image Studio](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/image-studio) | Review picture descriptions in a WinUI app before you export them |
| [Image organizer](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/image-organizer) | Find exact duplicates and tag pictures from the terminal |
| [Knowledge Assistant](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/knowledge-assistant) | Save text files in a library and get answers with a quote |
| [Private notes](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/private-notes) | Sort meeting notes into decisions and questions |
| [Receipt review](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/receipt-review) | Correct a sample receipt in a WPF app and check the total |
| [Streaming chat](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/chat-console) | Chat in the terminal with a model server you run |
| [Desktop OCR](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/desktop-ocr) | Add **Read text** to a WPF app |
| [Electron captions](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/electron-image-service) | Keep caption work out of the Electron window, with a simulated model |

## Search and chat

| Example | What it does |
|---|---|
| [Document search](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/document-search) | Keep a search index up to date as documents and access change |
| [Local search](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/local-search) | Compare word search with a tiny built-in model in Node |
| [Model lifecycle](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/model-lifecycle) | Switch a search model and its index together, and go back |
| [Retrieval quality](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/retrieval-quality) | Measure wrong matches on questions with no answer |
| [Generation quality](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/generation-quality) | Score three Qwen models on eight note questions |
| [Larger model](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/larger-model) | Ask a 4B model the same eight questions |
| [Direct GenAI](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/genai-direct) | Run one fixed task with ONNX Runtime GenAI |
| [Local chat adapters](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/local-chat) | Test chat code against simulated replies |
| [.NET provider switch](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/dotnet-local-pipeline) | Change providers without repeating output, simulated |

## Speed, hardware and setup

| Example | What it does |
|---|---|
| [Inference benchmark](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/inference-bench) | Measure start time, speed and memory for a search model |
| [Performance dashboard](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/performance-dashboard) | View those recorded results in a browser |
| [Performance lab](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/performance-lab) | Learn to compare timings, using made-up numbers |
| [Runtime lab](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/runtime-lab) | See what you gain by keeping a model loaded |
| [Vision robustness](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/vision-robustness) | See how noise and hidden parts change an image label |
| [Windows CPU comparison](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/windows-runtime-compare) | Compare Windows ML with standalone ONNX Runtime |
| [Artifact doctor](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/artifact-doctor) | Check that model files and settings match |
| [Worker lifecycle](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/worker-lifecycle) | Recover when a model is slow to start or stop, simulated |
| [Deployment preflight](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/deployment-preflight) | Check a made-up rollout for missing files and memory |
| [Platform qualification](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/platform-qualification) | List the evidence missing for each type of PC |

## Guides

- [15 short tutorials](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/tutorials.md) and the [browser field guide](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/guide/index.html), which you need to download to open
- [Framework recipes](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/frameworks.md) for WPF, WinUI, WinForms, MAUI, Electron, Tauri, Flutter, Python and C++
- [Workload prompts](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/workloads.md) and the [2026 landscape](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/landscape-2026.md)
- [Windows platform baseline](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/platform-32.md) and the [Windows ML and ONNX Runtime comparison](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/windows-runtime-compare.md)

## Results worth remembering

- **Search by meaning often returns something when it should return nothing.** With a small search model, both combined methods still showed a notice for 13 or 14 of 16 questions that had no answer. [Details](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/retrieval-quality)
- **A bigger model is not always enough.** Qwen3 4B passed six of eight note questions and answered one it should have refused. [Details](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/larger-model)
- **Windows ML and standalone ONNX Runtime gave identical scores** for one image model on a CPU. [Details](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/windows-runtime-compare.md)

## Commands that moved out

These commands now only say where the example is: `examples run assistant`, `examples run studio`, `examples run documents`, `evaluate retrieval`, `evaluate generation`, `benchmark` and `benchmark local`.
