# Choose a local AI example

New here? Pick one [featured example](#featured-examples). Everything else is an [experiment](#experiments): a small test of one idea, kept so you can check or copy it.

Use a checkout you trust and the made-up sample data, never customer data. Each example lists its own requirements.

Not sure which technology to use? Compare the [ways to run AI on Windows](../README.md#ways-to-run-ai-on-windows).

## How far each one was tested

| Word | Meaning |
|---|---|
| **Observed** | The real app or model ran on at least one Windows x64 PC. |
| **Compiled** | The code built. It was not run for real. |
| **Simulated** | Tests used stand-in replies or made-up data instead of a real model or service. |
| **Not recorded** | Tests are included, but the compatibility page has no result for it. |

None of these means the answers are right, or that your PC will behave the same. See [compatibility](../docs/compatibility.md) for the details and limits.

## Featured examples

| Example | What it does | What you need | Tested |
|---|---|---|---|
| [Foundry Local starter](foundry-local-starter/README.md) | Summarizes a text file with a model on your PC. Copy it to start your own app. | .NET 10 or 11 SDK, NuGet access (about 270 MB) and a model | **Observed** on CPU. Small models got facts wrong. The full app also ran on one NPU. |
| [Windows ML hardware choice](windows-ml-providers/README.md) | Tries an NPU or GPU safely, then falls back to the CPU. | .NET 10 or 11 SDK and NuGet access (about 52 MB). The model is built in. | **Observed** on CPU, and on the GPU and NPU of one Snapdragon PC, including the fallback. |
| [Windows AI APIs](windows-ai-operations/README.md) (experimental) | Reads text in a picture, describes a photo or drafts text with AI that Windows provides. | .NET SDK 11.0.101 for the checks. Real use needs a supported PC, usually a Copilot+ PC, and an app with package identity. | **Compiled** and **simulated** only. It has not produced real AI output. |
| [Office guide in WinUI 3](winui-local-ai/README.md) | Compares keyword search with a small search model in a Windows app. Start here for a new Windows app. | .NET SDK 11.0.101 and eight packages. The model is optional. | **Observed** with keywords and with the model. |
| [Local AI Explorer](local-ai-explorer/README.md) | Summarizes, chats, searches and describes pictures in one Windows app. Shows your saved models and what your PC can run. | .NET 10 or 11 SDK and the same eight packages. Foundry Local and models are optional. | **Observed** with six models. Picture labels were poor on abstract images. Downloading a model in the app was not tested for real. |
| [Node semantic search](node-semantic/README.md) | Searches by meaning from a Node app, with the model in a separate process. | PowerShell 7 and Node. Real search also needs .NET SDK 11.0.101, cached files and a model. | **Observed** on CPU. The model alone matched 5 of 10 sample questions; adding exact ID checks matched 9. |
| [Knowledge Assistant](knowledge-assistant/README.md) | Saves your text files in a library and answers simple questions with a quote. | .NET SDK 11.0.101 and the same eight packages. Models are optional. | **Observed** with keywords and with two models, on made-up files. |
| [Document search](document-search/README.md) | Keeps a search index up to date as documents and access change. | .NET SDK 11.0.101 and cached files. The model is optional. | **Observed** with two versions of one model. Meaning-based search returned a match for over half the questions with no answer. |
| [Meeting notes](meeting-assistant/README.md) | Turns a transcript into decisions, actions and open questions you can edit. | .NET SDK 11.0.101 and the same eight packages. Speech to text is optional. | **Observed** for speech to text: 5 word errors in 63 words from one computer voice. |

The four Windows apps in this table share [eight packages](winui-local-ai/feed.csv). The Office guide explains how to get them.

**Nothing to install?** With PowerShell 7.4 or later, try the [offline search demo](../README.md#try-offline-search-without-a-model).

## Experiments

These answer narrow questions. Some record a failed result on purpose. Read the example before you copy its code.

### Apps to try

- [Image Studio](image-studio/README.md): review picture descriptions in a WinUI app before you export them.
- [Image organizer](image-organizer/README.md): find exact duplicates and tag pictures from the terminal.
- [Knowledge Explorer](knowledge-explorer/README.md): search text files in a WPF app and check each quote. Collections last until you close the app.
- [Private notes](private-notes/README.md): sort meeting notes into decisions and questions in the terminal, by hand or with a model.
- [Receipt review](receipt-review/README.md): correct a sample receipt in a WPF app and check the total. Text recognition needs package identity.
- [Streaming chat](chat-console/README.md): chat in the terminal with a model server you run yourself.

### Text and chat models

- [Foundry Local notes](foundry-local-notes/README.md): summarize two sample notes after loading the model once.
- [Cached Qwen](cached-qwen/README.md): run three Qwen models straight from files already on your PC, without Foundry Local running.
- [Direct GenAI](genai-direct/README.md): run one fixed copy task with ONNX Runtime GenAI.
- [Local chat adapters](local-chat/README.md): test Ollama, llama.cpp and LM Studio code against **simulated** replies.
- [.NET provider switch](dotnet-local-pipeline/README.md): change model providers without repeating output. **Simulated**; no model runs.
- [Generation quality](generation-quality/README.md): score three Qwen models on eight note questions, including ones with no answer.
- [Larger model](larger-model/README.md): ask a 4B model the same eight questions. It passed six and answered one it should have refused.

### Search

- [Local search](local-search/README.md): compare word search with a tiny built-in model in Node. No download.
- [Knowledge console](knowledge/README.md): answer with a quote, then remove access and check that the answer goes away.
- [Retrieval quality](retrieval-quality/README.md): measure wrong matches on unanswerable questions. **Neither model version passed.**
- [Model lifecycle](model-lifecycle/README.md): switch a search model and its index together, and go back safely.

### Images and text recognition

- [Pretrained models](pretrained/README.md): label drawings or rank articles with small public models. Start here for ONNX models.
- [Local captions](local-caption/README.md): describe two generated pictures. The model added a detail that was not there.
- [Vision robustness](vision-robustness/README.md): see how shifts, noise and hidden parts change an image label.
- [Desktop OCR](desktop-ocr/README.md): add **Read text** to a WPF app. The tests do not open a WPF window.
- [Electron captions](electron-image-service/README.md): keep caption work out of the Electron window. **Simulated** model; no packaged app.

### Speed and hardware

- [Windows ML smoke test](windows-ml-smoke/README.md): run and train tiny models to check that Windows ML works.
- [Windows CPU comparison](windows-runtime-compare/README.md): compare two ONNX Runtime packages on the same three pictures.
- [Inference benchmark](inference-bench/README.md): measure start time, speed and memory for a search model.
- [Performance dashboard](performance-dashboard/README.md): view the benchmark's recorded results in a browser.
- [Performance lab](performance-lab/README.md): learn to compare two sets of timings, using **made-up** numbers.
- [Runtime lab](runtime-lab/README.md): see what you gain by keeping a model loaded.

### Setup, recovery and rollout

- [Artifact doctor](artifact-doctor/README.md): check that model files and settings match before loading them.
- [Worker lifecycle](worker-lifecycle/README.md): recover when a model is slow to start or stop. **Simulated**.
- [Deployment preflight](deployment-preflight/README.md): check a **made-up** rollout for missing files, memory and rollback problems.
- [Platform qualification](platform-qualification/README.md): list the evidence still missing for each type of PC.

## Quick things to run

Run these from the repository root. They need no model or download.

**With Node:** search by meaning, then see a wrong match.

```powershell
node examples/local-search/semantic.cjs guest auto maintenance
node examples/local-search/semantic.cjs guest auto tune
```

The first search ranks **Car repair** highest even though no words match. The result disappears when the guest loses access. The second is about audio, but it can still return a car document.

**With PowerShell 7:** check a rollout that should be blocked.

```powershell
pwsh -NoProfile -File examples/deployment-preflight/fleet.ps1 -Scenario failed-update
```

Expect **exit 2** and a list of reasons. Run it again without `-Scenario failed-update` to see plans that pass.

**With the Windows ML files already cached:** train a tiny model. Read the smoke test's requirements and telemetry limits first.

```powershell
pwsh -NoProfile -File examples/windows-ml-smoke/smoke.ps1 -RunLocal -Train
```

Missing or different files stop the run.

## Next steps

- Add search to your app: [integration guide](../docs/integration.md)
- Pick a command: [CLI guide](../docs/cli.md)
- Fit local AI into your framework: [framework guide](../docs/frameworks.md)
- Fix a problem: [troubleshooting](../docs/troubleshooting.md)
- Get model files: [download steps](pretrained/acquisition.md). They show a preview first and download only when you ask.
