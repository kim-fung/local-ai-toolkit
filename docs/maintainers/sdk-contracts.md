# Check SDK examples for drift

Run both commands from the repository root with PowerShell 7 before a candidate and whenever editing a product guide, its sources or the cached binding check:

```powershell
pwsh -NoProfile -File tools/check-sdk-contracts.ps1
pwsh -NoProfile -File tools/test-sdk-contracts.ps1
```

The first command compares repository text with [the reviewed expectations](../../tools/sdk-contracts.json). A mismatch fails the command and names the file, section and expected text or fence count. The second command changes copies in memory. It checks that unrelated prose and line wrapping can change, while mutations to releases, link targets, calls and evidence fail. Neither command uses the network, reads a package cache, runs the examples or invokes a compiler.

## What the snapshot covers

**Documentation snapshot: 2026-12-21.** These distinctions come from the guides and [binding record](binding-checks.md). A passing check carries no new review or build date.

| Guide | Documented target and examples | Evidence boundary |
|---|---|---|
| [Foundry Local](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/foundry-local.md) | C# 2.5.0; catalog lookup, registration, provider acquisition, preflight and streaming | Tagged sample dependencies pin 2.2.1. The guide records source review only; compilation and device behavior remain unverified. |
| [Windows ML](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ml.md) | Microsoft.Windows.AI.MachineLearning 2.6.93 mapped to ORT 1.30.1; scoring and explicit provider selection | The recorded compilation used cached 2.5.96 with assembly warnings. The target pairing still needs separate verification. |
| [Windows AI APIs](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ai-apis.md) | Windows App SDK 2.7.2 stable; separate 2.7.1-experimental notes; classic and modern OCR | The recorded compilation used cached AI 2.7.0 and Windows SDK 10.0.26100.87 with assembly warnings. The example .NET 10 WPF target and installed recognition remain unverified by that check. |

The checker matches selected Markdown labels together with their exact URLs, including tags, fragments and release channels. It checks case-sensitive inline spans and selected C# fragments inside their respective fences in document order. Whitespace runs collapse to one space. Identifier boundaries reject both `OtherScore` and `other.Score` in place of `Score(candidate, pixels, labelCount: labels.Length)`. The mutations also check for a longer enum member name.

The 2026-12-22 comparison links cover [Foundry C# chat](https://learn.microsoft.com/azure/foundry-local/how-to/how-to-use-native-chat-completions?pivots=programming-language-csharp), [WinUI tensor handling](https://learn.microsoft.com/windows/ai/models/get-started-onnx-winui) and [registration](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.machinelearning.executionprovidercatalog.registercertifiedasync). Mutations cover ordinary-text filtering, preview deltas, disposal, empty notes and drafts, label counts, finite scores and missing or ambiguous NPUs. Offline registration is now an exact inline prerequisite, checked separately from selection and compiled in its own wrapper. Replacing it with acquisition still fails.

OCR mutations reject returning aggregate `Text` instead of joining classic lines, dropping either line separator or removing the cancellation token from recognition or modern recognizer creation.

The checker parses [the optional binding script](../../tools/test-windows-bindings.ps1) without executing it. Each of `$win`, `$ml` and `$ai` must have exactly one direct, top-level assignment of the literal path recorded in `pins`. Comments and assignment spacing are harmless. Syntax errors, commented originals with replacement paths, computed values and additional assignments (including nested or differently cased writes) fail the check. The binding notes and selected DLL references still use literal text checks.

The assignment check is conservative: even a duplicate assignment inside an unused branch requires review. It does not trace execution order, indirect writes such as `Set-Variable`, or which assemblies ultimately load.

This is a text comparison for the current Markdown layout. It cannot resolve overloads, detect every contradictory addition, validate upstream content or establish runtime support. Renaming a local variable in a checked call can require review. An unchanged URL can point to changed documentation.

## Resolve a failure

1. Compare the failing excerpt with the last reviewed guide and its dated primary source. Check the package name, version, channel, source tag, parameter order, return type and cancellation behavior. Leave unresolved claims open.
2. Keep source review, cached compilation and installed behavior separate. Preserve the historical inputs, dates and warnings. Record any new evidence with its own date and exact inputs. The [optional binding check](binding-checks.md) requires separate approval and covers four Windows fragments plus inline registration, not Foundry Local.
3. For an intentional change, review the guide and JSON diff together. `evidence` holds short literal excerpts, `sources` maps labels to destinations, and `inline` lists spans without backticks (use `member` and `count` for repetitions). Each `examples` entry holds literal fragments for one C# fence in order. Keep the expectations independent of the guide; avoid regenerating them from the text under test.
4. Update affected [mutations](../../tools/test-sdk-contracts.ps1), add a case for any newly discovered drift and rerun both commands. A stale mutation means its original text disappeared; choose a replacement that still exercises the same risk.
