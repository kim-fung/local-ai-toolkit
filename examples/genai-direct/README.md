# Direct ONNX Runtime GenAI smoke (Windows x64)

**Experiment.** See [all examples](../README.md).

This runs one fixed synthetic copy request using `Microsoft.ML.OnnxRuntimeGenAI.Foundry` 0.20.0, its managed binding and ONNX Runtime 1.32.0. **It does not activate the Foundry Local SDK.** No manager, catalog, host, registration, provider download, service or user prompt is involved. Unlike [cached-qwen](../cached-qwen/README.md), this uses GenAI's tokenizer and generator rather than a hand-written decoding loop.

Use a trusted private checkout on a fixed disk, PowerShell 7 x64, the installed .NET 11.0.101 SDK and 11.0.1 reference pack/runtime. The six MIT packages named in [runtime.psd1](runtime.psd1) must already be in the [reviewed folder feed](../../docs/foundry-build.md#full-lock-and-new-transfer-ledger). No restore or package acquisition is performed. The runner extracts only the listed DLLs and verifies their SHA-256 values before compiling with the installed C# compiler. Two CS1701 warnings were observed when referencing the .NET 8 bindings against .NET 11; the smoke passed on this combination.

```powershell
# Default: blocked before feed or cache access (exit 2).
pwsh -NoProfile -File examples/genai-direct/run.ps1
# Default guard and altered-sidecar test using a fake cache; needs the feed and SDK.
pwsh -NoProfile -File examples/genai-direct/test.ps1
# Only with permission to read, copy and run this specific local export:
pwsh -NoProfile -File examples/genai-direct/run.ps1 -RunLocal
```

The only model source is the existing `.foundry/cache/models/Microsoft/qwen3-1.7b-generic-cpu-2/v2` export under the current profile. Stop other writers and allow at least 2 GiB of staging space. The launcher reads only `model.onnx`, `genai_config.json` and `tokenizer.json` from the [Medium pins](../cached-qwen/pins.psd1), plus `tokenizer_config.json` pinned in [run.ps1](run.ps1). All four are checked before and after copying. The additional pin records the observed local sidecar, not upstream authenticity or license approval. No template, script or other cache file is copied or executed. No edits to the source export are needed.

The compiler and inference processes use a fresh working directory under ignored `.local-deps`, a minimal environment with private temporary and profile paths, and a 120-second deadline each. The runner removes its own directory on handled exit. A hard interruption can leave a `run-<guid>` directory; verify ownership before removal. ORT telemetry is disabled after environment creation. This is local file execution, **not** an OS sandbox, network trace or guarantee of zero attempted egress. The pinned graph has empty provider options; device placement was not traced.

## Observed result

The [C# generation loop](https://learn.microsoft.com/windows/ai/models/get-started-models-genai#submit-the-prompt-to-the-model) used greedy decoding and a 128-token total limit. The fixed prompt encoded to 42 tokens. The response decoded to `MAPLE` (two tokens), then `IsDone()` became true on a step with no additional token. The initial check incorrectly required a visible EOS ID; this binding did not return one. The smoke requires that final no-growth step below the cap and an exact case-sensitive match after trimming whitespace. It never prints a mismatched response.

Exit 0 means the copy check passed, 1 indicates a mismatch or incomplete response, and 2 indicates a blocked prerequisite or caught runtime error. Compiler and abnormal child failures can also propagate nonzero codes. This single result does not establish general quality, compatibility with other exports or the behavior of the [Foundry Local application](../foundry-local-notes/README.md).
