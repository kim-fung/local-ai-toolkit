# Optional Windows binding check

For maintainers only, outside the skill package. On Windows, after approving local SDK and cache inspection, run from the repository root:

```powershell
pwsh -NoProfile -File tools/test-windows-bindings.ps1 -Inspect
```

The check reads exactly two `csharp` fences in order from each guide under `plugins/windows-local-ai/skills/windows-local-ai/references/`. In `windows-ml.md`, `Score` checks the score count against the label count. The selection method takes `epName`, `modelPath`, `pixels` and `labels` and returns candidate scores. The script also extracts the single inline `RegisterCertifiedAsync` statement into a separate async initializer. Compilation cannot establish that startup ran before selection.

In `windows-ai-apis.md`, classic and modern OCR become separate async methods taking a `SoftwareBitmap`, a `CancellationToken` and, for classic OCR only, a `Language`. The wrapper adds imports, signatures and `#line` mappings, not replacement API implementations. Other inline code, prose and other guides are outside this check.

## Local inputs and differences

The script selects the highest stable 11.0 SDK and 11.0 `Microsoft.NETCore.App.Ref` pack under `%ProgramFiles%\dotnet`. It invokes the SDK's Roslyn `csc.exe` directly with `-noconfig -nostdlib -target:library`, all `ref/net11.0` assemblies and these fixed references from `$HOME/.nuget/packages`:

| Cached package | Managed references | Difference from guide |
| --- | --- | --- |
| Microsoft.Windows.AI.MachineLearning 2.5.96 | `net8.0-windows10.0.17763.0`: bundled Microsoft.ML.OnnxRuntime and MachineLearning projection | Not 2.6.93; does not verify the guide's ORT 1.30.1 pairing. |
| Microsoft.WindowsAppSDK.AI 2.7.0 | `net6.0-windows10.0.17763.0`: Microsoft.Graphics.Imaging, Microsoft.Windows.AI, AI.Foundation and AI.Imaging projections | Not the 2.7.2 Windows App SDK baseline. |
| Microsoft.Windows.SDK.NET.Ref 10.0.26100.87 | `net9.0`: Microsoft.Windows.SDK.NET and WinRT.Runtime | Not a build of the example .NET 10 WPF target with Windows 19041 contracts. |

There is no project evaluation, restore, download, installation, analyzer or source generator. Source and library output are temporary and removed on exit. Use only licensed local inputs for diagnostics; do not redistribute the assemblies or output.

## Interpret the result

On 2026-12-22, SDK 11.0.101 and reference pack 11.0.1 compiled all four fragments with the same pins and CS1701 warnings after the OCR edits. This checks the calls, not whether cancellation stops work or copied text preserves line breaks. Test both in the installed app.

On 2026-12-22, SDK 11.0.101 and reference pack 11.0.1 compiled the revised four fragments and inline registration with the same pins and seven CS1701 warnings. Neither classifier outputs nor provider availability were tested.

- **0 — compiled.** On 2026-12-21, SDK 11.0.101 and reference pack 11.0.1 compiled all four fragments with CS1701 warnings about assumed framework assembly matches across versions. Warnings remain visible. This says nothing about runtime resolution, package identity, activation, model readiness, UI, inference, hardware placement or correctness. No sample or generated library runs.
- **1 — failed.** Check compiler diagnostics against the Markdown lines, then distinguish a wrapper or version mismatch from a guide error. Missing, empty or extra fences also fail. Recheck after changes to the examples or projections.
- **2 — not checked.** Without `-Inspect` the script stops before inspection. Unsupported platforms, missing SDK/pack or absent pinned package references also stop without fetching substitutes.

For a manual review, compare each call and parameter type with the intended version's local assembly metadata. Record that as review, not compilation. Confirm the actual target separately in the consuming project's approved build environment.
