# Choose a local AI example

Already have a model? [Create an app for it](../README.md#use-a-model-you-already-have) first. To see complete samples, pick one below. Older experiments are in the [archive](../ARCHIVE.md).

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

## Examples

| Example | What it does | What you need | Tested |
|---|---|---|---|
| [Local AI Explorer](local-ai-explorer/README.md) | Finds your saved models, tries one on your text and gives you the code to use it, in one Windows app. | .NET 10 or 11 SDK and eight packages. Foundry Local and models are optional. | **Observed** with Foundry Local and three small example models. Ollama, LM Studio and downloads were **simulated** in the app. |
| [Foundry Local starter](foundry-local-starter/README.md) | Summarizes a text file with a model on your PC. Copy it to start your own app. | .NET 10 or 11 SDK, NuGet access (about 270 MB) and a model | **Observed** on CPU. Small models got facts wrong. The full app also ran on one NPU. |
| [Windows ML hardware choice](windows-ml-providers/README.md) | Tries an NPU or GPU safely, then falls back to the CPU. | .NET 10 or 11 SDK and NuGet access (about 52 MB). The model is built in. | **Observed** on CPU, and on the GPU and NPU of one Snapdragon PC, including the fallback. |
| [Pretrained models with Windows ML](pretrained/README.md) | Labels drawings or ranks articles with small public ONNX models. | .NET SDK 11.0.101, cached packages and [model files](pretrained/acquisition.md) | **Observed** on CPU. |
| [Windows AI APIs](windows-ai-operations/README.md) (experimental) | Reads text in a picture, describes a photo or drafts text with AI that Windows provides. | .NET SDK 11.0.101 for the checks. Real use needs a supported PC, usually a Copilot+ PC, and an app with package identity. | **Compiled** and **simulated** only. It has not produced real AI output. |
| [Office guide in WinUI 3](winui-local-ai/README.md) | Compares keyword search with a small search model in a Windows app. | .NET SDK 11.0.101 and eight packages. The model is optional. | **Observed** with keywords and with the model. |
| [Node semantic search](node-semantic/README.md) | Searches by meaning from a Node app, with the model in a separate process. | PowerShell 7 and Node. Real search also needs .NET SDK 11.0.101, cached files and a model. | **Observed** on CPU. The model alone matched 5 of 10 sample questions; adding exact ID checks matched 9. |
| [Meeting notes](meeting-assistant/README.md) | Turns a transcript into decisions, actions and open questions you can edit. | .NET SDK 11.0.101 and eight packages. Speech to text is optional. | **Observed** for speech to text: 5 word errors in 63 words from one computer voice. |

The Windows apps in this table share [eight packages](winui-local-ai/feed.csv). The Office guide explains how to get them.

**Using Ollama or LM Studio?** [Create an app](../README.md#use-a-model-you-already-have) instead of copying an example.

**Nothing to install?** With PowerShell 7.4 or later, try the [offline search demo](../README.md#try-offline-search-without-a-model).

## Supporting code

The examples above use files from these folders. They also run by themselves, but they are not the place to start.

- [Windows ML smoke test](windows-ml-smoke/README.md): run and train tiny models to check that Windows ML works
- [Cached Qwen](cached-qwen/README.md): run three Qwen models straight from files already on your PC
- [Foundry Local notes](foundry-local-notes/README.md): summarize two sample notes after loading the model once
- [Local captions](local-caption/README.md): describe two generated pictures. The model added a detail that was not there
- [Knowledge console](knowledge/README.md): answer with a quote, then remove access and check that the answer goes away
- [Knowledge Explorer](knowledge-explorer/README.md): search text files in a WPF app and check each quote

## Next steps

- Compare your options: [ways to run AI on Windows](../docs/providers.md)
- Add search to your app: [integration guide](../docs/integration.md)
- Pick a command: [CLI guide](../docs/cli.md)
- Fix a problem: [troubleshooting](../docs/troubleshooting.md)
