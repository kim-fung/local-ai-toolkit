# Optional offline Add smoke test

Developer-only, independent local testing. From the repo root in x64 PowerShell 7 on Windows:

```powershell
./examples/windows-ml-smoke/smoke.ps1            # BLOCKED, exit 2
./examples/windows-ml-smoke/smoke.ps1 -RunLocal  # actual inference
./examples/windows-ml-smoke/test.ps1 -RunLocal   # also checks opt-in, missing and invalid DLLs
```

Requires the installed .NET SDK 11.0.101 and runtime/reference pack 11.0.1 under `%ProgramFiles%\dotnet`, plus trusted local `Microsoft.Windows.AI.MachineLearning` 2.5.96 and `System.Numerics.Tensors` 9.0.0 under `%USERPROFILE%\.nuget\packages`. Missing prerequisites or different DLL hashes block execution (2); other failures are nonzero. The hashes pin the tested cache bytes, not publisher identity. Only use packages you have rights to test. No redistribution rights are implied; do not commit or distribute binaries.

The script verifies temporary copies, compiles directly with Roslyn, opts out of .NET CLI telemetry, disables ORT telemetry before session creation and removes its temporary directory. No restore, explicit downloads, application network requests or provider provisioning. [ORT initialization](https://github.com/microsoft/onnxruntime/blob/v1.28.3/onnxruntime/core/session/environment.cc#L389-L391) precedes telemetry disablement; [platform telemetry](https://github.com/microsoft/onnxruntime/blob/v1.28.3/docs/Privacy.md) and zero egress are unverified. [Windows ML 2.5.96 ships ORT 1.28.3](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions); this check cannot qualify a different release. CS1701 is expected here: the cached binding targets .NET 8 and the compiler uses .NET 11 references.

`Smoke.cs` authors the graph in memory using [onnx.proto](https://github.com/onnx/onnx/blob/main/onnx/onnx.proto). `08 08` sets IR 8; `3A 46` opens the 70-byte graph. `0A 0E` starts its single node (`a`, `b` → `c`, `Add`); `5A` and `62` mark inputs and output, each typed FLOAT (1) with one dimension of size 2. `42 02 10 0D` imports default opset 13. No weights or external model.

Exit 0 requires actual ORT results `[5,7]` and `[-3,0]` and rejection of a length-one `a`. This tests the [runtime shipped with Windows ML](https://learn.microsoft.com/windows/ai/new-windows-ml/run-onnx-models), **not** Windows ML execution-provider qualification, selection, hardware placement, performance or deployment readiness. Other blocked checks remain blocked.
