# Choose hardware with Windows ML

**Featured example.** See [all examples](../README.md).

A small .NET console app that asks Windows ML which hardware it can use, tries an NPU or GPU safely, and falls back to the CPU. It runs a tiny built-in model that adds numbers, so there is nothing else to download.

You need Windows x64, the .NET 11 SDK and access to a NuGet feed. The first build downloads about 52 MB for Windows ML, plus the Windows SDK reference package if you do not have it.

## Run it

From this folder:

```powershell
dotnet build -c Release
dotnet run -c Release                  # try an NPU, then the CPU
dotnet run -c Release -- --prefer gpu  # try a GPU, then the CPU
dotnet run -c Release -- --prefer cpu
```

On a PC with no NPU, expect output like this:

```text
Windows ML providers for this PC: 0
Devices ONNX Runtime can use:
  CPUExecutionProvider on CPU
No usable NPU.
Using the CPU instead.
Ran with CPU: 7 + -2 = 5, 3 + 4 = 7
```

It exits 0 when the model ran, 1 when Windows ML failed and 2 for wrong options.

## What to copy

- **Finding providers.** `ExecutionProviderCatalog` lists the hardware support Windows ML offers this PC. The app only [registers providers already installed](https://learn.microsoft.com/windows/ai/new-windows-ml/register-execution-providers). [Installing missing ones](https://learn.microsoft.com/windows/ai/new-windows-ml/initialize-execution-providers) downloads files, so ask the user first.
- **Testing a device in a separate process.** A driver fault can end your app without an exception, so `try` and `catch` cannot save it. The app runs the model in a child process first and uses the device only if that succeeds.
- **Skipping the software adapter.** With no real GPU, Windows can offer a software one that looks like a GPU. `--include-software` turns this check off so you can see the fallback work.

To use your own model, replace the bytes in `Run` with `new InferenceSession(path, options)` and change the inputs. Use your real model in the child process test too: a device can run one model and fail on another.

## What was tested

22 December 2026, one Windows x64 virtual machine with no NPU or real GPU, Windows ML 2.5.96:

| Case | Result |
|---|---|
| CPU | Ran |
| NPU or GPU requested, none available | Fell back to the CPU |
| Software adapter through DirectML | The child process crashed (`0xC0000409`) and the app fell back to the CPU |

Windows ML offered this machine no extra providers, so registering one was **not** exercised. No NPU or real GPU run has been tested. "Ran with" names the device the app asked for; ONNX Runtime can still run parts of a model on the CPU. See the [Windows ML guide](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ml.md) for checking that.
