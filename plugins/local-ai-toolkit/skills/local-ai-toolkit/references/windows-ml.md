# Run an existing ONNX model with Windows ML

**Start with the working app.** For a Windows defect classifier, consider modern Windows ML when Windows-managed execution providers (EPs) could simplify deployment across PCs. It supplies ONNX Runtime (ORT); keep the existing preprocessing, decision rules and UI. Don't port a working cross-platform ORT stack just because one chip dominates the fleet. This is not the legacy `Windows.AI.MachineLearning` API. For an unrelated installer bug, debug the installer; don't add inference dependencies.

If placement is unclear and changes the plan, ask: **If the NPU is unavailable, may the app classify on CPU?** Record the answer, required devices, offline boundary (including first launch), maximum missed-defect rate and response deadline. Use the project's existing permissions for ordinary edits and tests. Obtain specific permission for device inspection, provisioning and trace collection. Without access, give the procedure and mark results unverified.

Sources and release examples checked 2026-12-21. WinUI and registration API comparisons added 2026-12-22. The C# fragments compiled against cached 2.5.96 with assembly warnings. The 2.6.93 target below is source-reviewed; rebuild against the app's lock and test the installed binary before relying on it.

## Freeze the contract and package

1. Save the incumbent results for approved, held-out inputs: a known defect, a clean part and a borderline case. Include corrupt input that must return an error, not “clean.” Record the graph hash, external weights, label order, input/output names, types, shapes, RGB order, resize/crop, normalization, layout and score interpretation. Compare raw scores within a declared tolerance **and** final decisions. A label mismatch on CPU blocks acceleration work.
2. For a [C# Windows target](https://learn.microsoft.com/windows/ai/new-windows-ml/get-started) (.NET 8+, x64 or Arm64), this example uses [Microsoft.Windows.AI.MachineLearning 2.6.93](https://www.nuget.org/packages/Microsoft.Windows.AI.MachineLearning/2.6.93), [mapped to ORT 1.30.1](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions). Isolate the Windows adapter. Check transitive dependencies and native output for competing ORT binaries; don't layer a second engine over the existing one. Record the loaded versions, not just the SDK reference.
3. Follow the [deployment matrix](https://learn.microsoft.com/windows/ai/new-windows-ml/distributing-your-app). The standalone self-contained Windows ML package supplies the engine, not the .NET runtime, model or every vendor EP. For framework-dependent Windows App SDK deployment, stage the matching shared runtime and verify bootstrap in the installed app. Package the graph, relative external data and labels together under an app-controlled path. Verify model, runtime and provider redistribution rights separately. Missing rights or offline prerequisites block shipment.

## Bind one known input before adding acceleration

For pretrained assets pin both the original model and the exact export. Inventory every graph, external tensor, label, tokenizer and processor in the **unpacked** package. Require reviewed file names, sizes, SHA-256 digests and redistribution terms before shipping. Never complete a partial revision from a machine cache. Reject a swapped label file or incompatible operator set before accepting predictions.

For retrieval, check whether the model returns one vector or token states. Verify input types and axes against the resolved graph. If the model card calls for masked mean pooling, ignore padding, divide by the count of included tokens and L2-normalize only as specified. Reject invalid masks and nonfinite or zero vectors. Verify token IDs independently, including continuation pieces. Rebuild indexes and compare rankings and margins on held-out queries after quantization, even if dimensions stay fixed.

Inside a class import `System`, `System.Collections.Generic`, `System.Linq` and `Microsoft.ML.OnnxRuntime`. Check `InputMetadata` and `OutputMetadata`: one FP32 NCHW image, one FP32 score per label. Adapt names and dimensions. Don't infer normalization or repeat softmax. Compare [WinUI tensor handling](https://learn.microsoft.com/windows/ai/models/get-started-onnx-winui), the [Learn walkthrough](https://learn.microsoft.com/windows/ai/new-windows-ml/tutorial) and [tagged ORT binding test](https://github.com/microsoft/onnxruntime/blob/v1.30.1/csharp/test/Microsoft.ML.OnnxRuntime.Tests.Common/InferenceTest.cs).

```csharp
static float[] Score(InferenceSession session, float[] pixels, int labelCount)
{
    const int side = 224;
    if (labelCount < 1 || pixels.Length != 3 * side * side)
        throw new ArgumentException("Check labels and RGB crop");
    long[] layout = { 1, 3, side, side };
    using var crop = OrtValue.CreateTensorValueFromMemory<float>(pixels, layout);
    using var run = new RunOptions();
    var feeds = new Dictionary<string, OrtValue> { ["image"] = crop };
    using var batch = session.Run(run, feeds, new[] { "scores" });
    var row = batch[0].GetTensorDataAsSpan<float>();
    if (row.Length != labelCount) throw new InvalidOperationException("Label mismatch");
    foreach (float score in row)
        if (!(score >= float.MinValue && score <= float.MaxValue))
            throw new InvalidOperationException("Invalid defect score");
    return row.ToArray();
}
```

Verify CPU placement with `using var cpu = new InferenceSession(modelPath);`. Run `Score(cpu, pixels, labelCount: labels.Length)` per fixture. Keep pixels unchanged during inference. Load and run off-thread, reuse sessions, bound queues and discard canceled results. Drain before disposal.

## Choose a provider without promising placement

Check the [EP and driver matrix](https://learn.microsoft.com/windows/ai/new-windows-ml/supported-execution-providers). Downloadable catalog providers require Windows 11 24H2 (build 26100) or newer. Included CPU and DirectML have different requirements. Catalog compatibility isn't installation. For disconnected startup, [register installed certified EPs](https://learn.microsoft.com/windows/ai/new-windows-ml/register-execution-providers) once during initialization. Only in an approved connected setup may you substitute [EnsureAndRegisterCertifiedAsync](https://learn.microsoft.com/windows/ai/new-windows-ml/initialize-execution-providers); it may download and install providers.

Precondition for [explicit selection](https://learn.microsoft.com/windows/ai/new-windows-ml/select-execution-providers): successful registration. At disconnected startup use [the offline call](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.machinelearning.executionprovidercatalog.registercertifiedasync): `await Microsoft.Windows.AI.MachineLearning.ExecutionProviderCatalog.GetDefault().RegisterCertifiedAsync();`. In a separate method returning `float[]`, pass the approved `epName`, same `modelPath`, `pixels` and `labels`. Multiple adapters require verified mapping.

```csharp
var env = OrtEnv.Instance();
var approved = env.GetEpDevices().Where(d => d.EpName == epName);
var npus = approved.Where(d => d.HardwareDevice.Type == OrtHardwareDeviceType.NPU).ToArray();
if (npus.Length == 0) throw new InvalidOperationException("NPU unavailable");
if (npus.Length > 1) throw new InvalidOperationException("Map scanner to adapter");
using var options = new SessionOptions();
options.AppendExecutionProvider(env, npus, new Dictionary<string, string>());
using var candidate = new InferenceSession(modelPath, options);
return Score(candidate, pixels, labelCount: labels.Length);
```

Test GPU separately with its corresponding device type and supported options. A preference policy such as `PREFER_NPU` permits other outcomes. Even explicit selection can leave graph work on CPU. **This example measures a candidate, not an NPU-only enforcement mechanism.** If execution elsewhere is forbidden, don't run production inputs without a validated fail-closed configuration.

For example, suppose a line scanner requires all inference on the NPU for batches of one through eight. Batch one passes, but batch eight assigns a resize node to CPU. Report mixed execution and reject that configuration, even if it meets the deadline. Retest the complete permitted range after correcting the graph. Record requested and observed device, EP version, graph hash, shapes, numerical precision and driver together; don't infer execution precision from a quantized filename.

For mandatory NPU qualification on this pinned ORT version, consider `options.AddSessionConfigEntry("session.disable_cpu_ep_fallback", "1");` before creating the session. Do not explicitly append CPU EP. Handle session creation failure as unavailable. The [ORT setting](https://github.com/microsoft/onnxruntime/blob/v1.30.1/include/onnxruntime/core/session/onnxruntime_session_options_config_keys.h#L343-L356) blocks CPU EP fallback only. It cannot prove which hardware a vendor provider uses internally.

## Prepare only when needed

For model-only work, reuse [winml-cli v0.5.0](https://github.com/microsoft/winml-cli/blob/v0.5.0/README.md) and the upstream [CLI workflow](https://github.com/microsoft/winml-cli/blob/eac2b1686/skills/use-winml-cli/SKILL.md). Check installed help, acquisition and telemetry permissions first. Its x64 Python 3.11 setup is not an app prerequisite. Inspect the graph and analyze target coverage. For metrics alone use [perf](https://learn.microsoft.com/windows/ai/new-windows-ml/command-line/commands/perf); cached builds and random tensors don't establish a deliverable or accuracy. For distribution, build explicitly, record configuration and hashes, then measure and ship that exact artifact.

For requested tuning, change one variable at a time. Test shape buckets at boundaries. Calibrate static quantization on representative data separate from acceptance fixtures. Recheck quality and partitioning after fusion or precision changes. Keep [compiled models](https://learn.microsoft.com/windows/ai/new-windows-ml/model-compilation) with their companion data; invalidate incompatible caches after graph, options, shape, engine, EP, driver or device changes. Retain the original graph for authorized rebuilding.

## Decide from installed-app evidence

- **Where did it run?** Correlate [Windows ML logs](https://learn.microsoft.com/windows/ai/new-windows-ml/logs) with [ORT profiling](https://onnxruntime.ai/docs/performance/tune-performance/profiling-tools.html) for the same session and request. Separate host preprocessing, transfers and residual CPU graph work. Never add provider-wide counts repeated across devices. Require device-specific traces and vendor confirmation for ambiguous fused partitions across supported shapes. Report mixed or unknown placement, not full coverage. Keep sensitive inputs and machine identifiers out of reports.
- **Did it help?** On each required tier compare incumbent, CPU and each claimed accelerator at matched quality, inputs, concurrency and power mode. Separate provisioning, cold compile/load and first result from repeated warm end-to-end p50/p95, throughput, peak memory and sustained power. Include queueing, copies and postprocessing; report sample counts and failures. If targets pass, keep the provider. If not, profile first. Fix dominant image decoding before changing inference. If inference dominates, compare tuned EP settings against a maintainable vendor SDK on the same chip, including packaging, servicing and rollback costs.
- **What breaks offline?** Test a clean disconnected install with and without the intended provider. On missing hardware, registration failure, load failure or device loss, report the failed stage. For optional acceleration, switch visibly only to a separately validated CPU path meeting the deadline. If a required fleet tier misses it, the rollout fails. For mandatory NPU, disable classification and offer approved provisioning or repair. Mark absent hardware untested; retest after repair with the same fixtures and traces.

## Keep experiments out of deployment

The [platform card](https://learn.microsoft.com/windows/ai/cards/windows-ml-platform-card) restricts experimental Runtime, Task APIs, GGUF integration, local endpoint and DX CGC to development/test devices with test data. No end-user distribution, personal or sensitive data, or decisions affecting people. For an opted-in [CGC compilation experiment](https://learn.microsoft.com/windows/ai/new-windows-ml/runtime/model-compilation-execution), qualify the model and driver on a supported Direct3D 12 GPU, then compare outputs and latency against a baseline on that GPU. Shared DirectX fallbacks are not CPU execution. Exclude CGC for mandatory NPU even if faster; qualify any separate CPU route independently.
