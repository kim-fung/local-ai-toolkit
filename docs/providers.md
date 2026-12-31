# Compare ways to run AI on Windows

Start from what your app must do, who installs the model and which PCs you need to support. No option here is the default. If what you use now works well, you may not need to change it.

Our own evidence is in the [compatibility page](compatibility.md). The rest comes from each project's documentation, checked in December 2026.

## At a glance

| Option | Good for | Your users need | You look after |
|---|---|---|---|
| [Ollama](https://docs.ollama.com/) or [LM Studio](https://lmstudio.ai/docs) | Using models you already have, prototypes and your own tools | The same app, with its server running and the model downloaded | A clear message when the server is off |
| [Foundry Local](https://learn.microsoft.com/windows/ai/foundry-local/get-started) | Chat, summaries and speech in an app you ship | Nothing extra to install. The model downloads on first use | Which model to use, the download and its license |
| [Windows ML](https://learn.microsoft.com/windows/ai/new-windows-ml/overview) | Your own ONNX model on a CPU, GPU or NPU | A supported Windows version. GPU and NPU support can download separately | The model, plus preparing its input and reading its output |
| [Windows AI APIs](https://learn.microsoft.com/windows/ai/apis/) | Built-in tasks, such as reading text in a picture | A supported PC, usually a Copilot+ PC. [Support differs by feature](https://learn.microsoft.com/windows/ai/apis/#supported-hardware) | App packaging and a fallback for other PCs |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) | Shipping a GGUF model with full control | Nothing extra, if you include it | Native files for each type of PC, updates and the model |
| [ONNX Runtime](https://onnxruntime.ai/docs/) | The same model on Windows and other systems | Nothing extra, if you include it | Native files, hardware support and updates |
| No model | Exact words, codes, totals and fixed rules | Nothing | Ordinary code |

You can combine them. For example, use a Windows AI API where the PC supports it, Foundry Local elsewhere, and a manual step when neither works.

## Questions that usually decide it

1. **Can your users install another app?** If not, Ollama and LM Studio are better for development than for shipping.
2. **Which PCs must it work on?** If some have no NPU, you need an option that also runs on a CPU, or a feature that can be turned off.
3. **Which model format do you have?** GGUF files suit Ollama, LM Studio and llama.cpp. ONNX files suit Windows ML and ONNX Runtime. Foundry Local uses models from its own catalog.
4. **Must it work offline the first time?** Then include or install every file beforehand and test with the network off. A model that works offline later may still need a download first.
5. **Do you need a chat model at all?** Search, labels and reading text often work better with a small model made for that task, or with none.

## Windows ML or ONNX Runtime?

Windows ML includes ONNX Runtime, so the code is similar. Windows ML can find, download and update GPU and NPU support for you. With ONNX Runtime on its own, you choose and ship those parts, which also works on other systems.

In [our one comparison](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/windows-runtime-compare.md), both gave **identical scores** for the same image model on a CPU, with similar speed. That is no reason to switch if one already works for you. We did not compare GPUs or NPUs.

## Does "local" really mean local?

- Ollama can also run [cloud models](https://docs.ollama.com/faq), and both Ollama and LM Studio can be set up to use other PCs. Check the settings before you send private text.
- A library can contact the internet to look for models or updates, even when the model runs on the PC.
- Your coding agent may send code and text to an online model while you build.

## Try before you decide

Test the same task, with your own examples, on the slowest PC you support:

1. Is the answer right? Read it yourself, including cases where it should say it does not know.
2. How long does the first run take, and the next ones?
3. How much memory does it use while other apps are open?
4. What happens when the model is missing, the PC is offline or someone cancels?

For summaries, [`evaluate summarize`](cli.md#knowledge-and-evaluation) times models on your own notes and shows you every summary. To see which hardware Windows ML can use on a PC, run the [hardware sample](../examples/windows-ml-providers/README.md).

## Next

- [Create an app for a model you have](cli.md#create-an-app-for-a-model-you-have)
- [Create a Foundry Local app](starters.md#generate-a-foundry-local-app)
- [Fit local AI into your app framework](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/frameworks.md) (archived)
