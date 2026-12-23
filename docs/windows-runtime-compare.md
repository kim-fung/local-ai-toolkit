# Windows ML distribution or standalone ONNX Runtime?

For this offline MobileNetV2 classifier, **both CPU paths produced identical scores**. If the app already uses Windows ML 2.5.96, this test gives no accuracy reason to replace its runtime. If the app needs only a fixed CPU graph and controls its own updates, the standalone pair worked without Windows ML activation. Neither result establishes an accelerator advantage.

## Reproduce offline

From the reviewed checkout in Windows x64 PowerShell 7:

```powershell
pwsh -NoProfile -File examples/windows-runtime-compare/test.ps1
pwsh -NoProfile -File examples/windows-runtime-compare/test.ps1 -RunLocal
```

The first command only verifies refusal without consent, including when a directory is supplied. The second compiles and executes two fresh workers. It expects the [pinned MobileNetV2](../examples/pretrained/assets.json) in `$env:TEMP/local-ai-toolkit/models`; pass `-Directory` for another fixed local folder outside the checkout. No labels or personal images are needed. Missing model tested: blocked, exit 2. Treat any nonzero exit as no comparison; do not use partial timings.

Use the existing x64 .NET SDK 11.0.101, runtime and reference pack 11.0.1, the [Windows ML and System.Numerics.Tensors 9.0.0 cache](../examples/ort-runtime.ps1), and both `Microsoft.ML.OnnxRuntime` and `.Managed` 1.32.0 packages in `examples/foundry-local-notes/.local-deps/feed`. The [runner](../examples/windows-runtime-compare/run.ps1) checks staged DLL digests (including [standalone pins](../examples/genai-direct/runtime.psd1)) and model length and digest. The installed toolchain is trusted. Worker staging and scores are temporary. No restore, download, Foundry service, Windows ML catalog activation, provider registration, driver changes or tracing. Workers opt out of CLI telemetry and disable ORT telemetry at environment initialization; this isn't a network audit.

## One observed Windows x64 run

This table records the observation documented in revision `bd14847` on 2026-12-21. The [platform baseline](platform-32.md) records a different run, documented in `9d8bb27`. These are documentation revisions. The original execution commits, machine identities and raw traces are unavailable here. Keep each pair together and repeat the comparison on the intended machine before selecting a runtime.

| Direct ORT C# call path | Session ms | First ms | Cold ms | Warm median (range) ms | Staged dependency DLL bytes |
|---|---:|---:|---:|---:|---:|
| [Windows ML 2.5.96 → ORT 1.28.3](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions) | 54.755 | 28.996 | 274.201 | 10.202 (9.667–11.696) | 24,264,824 |
| [Standalone ORT 1.32.0](https://github.com/microsoft/onnxruntime/releases/tag/v1.32.0) | 53.471 | 27.840 | 260.655 | 9.571 (9.390–10.532) | 21,320,456 |

Both compiles emitted **CS1701**: the managed binding references System.Runtime 8.0.0.0 and compilation assumed compatibility with 11.0.0.0. These runs worked; verify binding policy in the shipping host. Bytes include the common tensors DLL, not the 13,964,571-byte model, host, app, optional providers or full package footprint.

The [same worker](../examples/windows-runtime-compare/Program.cs) explicitly requests CPU, one intra-op and one inter-op thread. Cold starts inside the worker before native load and ends after the first clock result. It includes graph read, session construction, drawing generation and first prediction, not process launch, compilation or staging. First and warm measurements include [RGB normalization, binding, inference and validation](../examples/pretrained/Vision.cs). Warm is five cycles of three drawings on the same session, after each drawing has run once. Fixed order and shared filesystem caches matter: an earlier run had warm medians of 11.919 and 16.201 ms respectively, reversing the ordering. Don't pick a winner from these samples.

| Synthetic input | Top five class IDs on both | Peak logit |
|---|---|---:|
| Clock | 892, 409, 826, 442, 884 | 19.333023 |
| Tennis ball | 852, 890, 722, 752, 429 | 17.818321 |
| Stripes only | 703, 421, 904, 340, 815 | 9.875008 |

The IR 7, opset 12 export accepted float32 `[1,3,224,224]` and returned `[1,1000]`. Maximum absolute difference across all 3,000 finite logits was zero, as was repeat drift. Gates: ≤0.0001 absolute drift, unchanged top-1 and expected clock and ball classes in the top five. Stripes have no target: a forced ranking isn't evidence of an object. Both rejected malformed protobuf, an in-memory IR 99 variant and one-channel input, then reproduced the valid clock exactly. These checks don't certify other exports or estimate real-world accuracy.

## Provider readiness and deployment

1. **Observed:** ORT `GetEpDevices()` exposed CPU and DML on 1.28.3 and CPU on 1.32.0. CPU sessions worked on both. Listing DML doesn't establish that its dependencies, graph coverage or performance are adequate. No GPU/NPU execution or per-node placement was measured.
2. **Not exercised:** the Windows ML `ExecutionProviderCatalog` API. [FindAllProviders](https://learn.microsoft.com/windows/ai/new-windows-ml/initialize-execution-providers) can list compatible providers that aren't installed. Installation, [registration](https://learn.microsoft.com/windows/ai/new-windows-ml/register-execution-providers), session selection and execution are separate checks. Neither worker discovers or provisions dynamic providers. The first uses Windows ML-distributed ORT binaries, not an end-to-end Windows ML lifecycle.
3. **Fallback:** CPU here is a tested baseline, not an observed automatic failover. If acceleration is optional and an approved provider is unavailable, explicitly open a CPU session, rerun a known fixture and disclose the selected mode. If acceleration is mandatory, block. Reject invalid models and inputs instead of retrying them on another device.
4. **Ship matched sets:** keep each managed/native pair together. Don't drop standalone DLLs into Windows ML or infer plugin compatibility from a successful load. Recheck deployment size, model terms, output drift and cold/warm budgets in the actual packaged app on each target device.
