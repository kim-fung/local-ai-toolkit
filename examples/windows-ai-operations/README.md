# Recognize text, describe a photo or draft text with Windows AI

**Experiment.** See [all examples](../README.md).

Use [Recognition.cs](Recognition.cs) to transcribe printed lines on a qualified Copilot+ PC. Call `await Recognition.ReadAsync(gates, bitmap, token)` for a selected image. The adapter uses `TextRecognizer`, not the caption generator. It returns detected lines in provider order separated by LF, without layout or confidence information. Compare the draft against the original, especially digits and small print. Never feed it into another model automatically. See the [device qualification matrix and evidence](../../docs/windows-api-qualification.md).

Use [Caption.cs](Caption.cs) in an existing packaged C# desktop app when someone wants a short, editable description of an ordinary photo. A generated caption can invent details. Require review before use. Keep manual authoring available, especially for sensitive imagery. Avoid medical, legal or financial decisions. For exact transcription see [desktop OCR](https://github.com/kim-fung/local-ai-toolkit/tree/v1.0.0-beta.6/examples/desktop-ocr).

Add [TextDraft.cs](TextDraft.cs) for a single user-written prompt, such as “Draft a two-sentence reminder for Friday's book club.” The host can offer the result for editing. Require human review of names, dates and claims. Never execute generated instructions.

## Run offline from the repository root

```powershell
pwsh -NoProfile -File examples/windows-ai-operations/check.ps1
pwsh -NoProfile -File examples/windows-ai-operations/check.ps1 -Inspect
pwsh -NoProfile -File examples/windows-ai-operations/check.ps1 -CheckIdentity
```

Windows, PowerShell 7 and an existing .NET SDK 11.0.101 with .NET 11 references and runtime under Program Files. No project restore, package dependencies for the synthetic suite, images, device probes or model calls. The runner compiles into a unique temporary directory and removes it on exit.

- **Default:** compiles all three adapters together with [synthetic doubles](Checks.cs). Checks exact call order, gate failures, invalid inputs, documented readiness and result states plus unknown values, provider failures, late cancellation, token forwarding, disposal, borrowed bitmap ownership and suppression of private text. Only the synthetic executable runs. Never define `SYNTHETIC` in the app.
- **`-CheckIdentity`:** optional negative control. Checks package identity of the test process without retrieving its name. Only confirmed absence permits the three simulated refusal tests; otherwise exits 2. No real Windows AI projection is loaded.
- **`-Inspect`:** separate compile only, excluding doubles. Reads cached Windows SDK .NET 10.0.26100.87 and Windows App SDK AI 2.7.0 projections (including ContentSafety and Text) in `$HOME/.nuget/packages`. Missing pinned compiler or projections yield exit 2. No acquisition. On 2026-12-21 the default passed 34 caption and 40 text cases; inspection compiled with .NET refs 11.0.1 and six CS1701 assembly unification warnings. Rebuild against the app's resolved stable packages and runtime before use.

## Installed host contract

Bring `Caption.cs` (shared gates, identity check and outcomes) and the desired `Recognition.cs` or `TextDraft.cs` into the Windows AI adapter. Keep activation or assembly-load failures outside the main workflow. Production checks the calling process identity independently. All other eligibility evidence comes from the installed host. Leave unknowns false or `Feature.None`. An all-true test fixture is never deployment evidence.

Set `QualifiedFor` only after verifying that specific contract: `Feature.Recognition`, `Feature.Description` or `Feature.Generation`. Independently set `UserConsentedTo` from the user's explicit choice for this input and operation. A policy grant is not consent. Neither field transfers to another feature. Discard the gates on replacement or withdrawal, cancel the token and suppress stale results. The bitmap and cleanup rules below apply to both imaging operations.

1. **PackagedProcess:** require MSIX and verify package identity in the process doing the work. **ManifestVerified:** inspect the shipped manifest for `systemai:Capability` named `systemAIModels` and applicable `TargetDeviceFamily` `MaxVersionTested` at least `10.0.26226.0`. Keep the app's minimum OS decision separate. **RuntimeInitialized:** confirm the matching stable Windows App SDK runtime and projection are loaded. See [setup and process checks](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ai-apis.md).
2. **QualifiedDeviceAndMarket:** validate a serviced Windows 11 Copilot+ PC with supported NPU and market. Learn lists China as unavailable and no CPU or GPU path for this operation. **PolicyAllows:** require permitted local processing and explicit selection. Honor denial at any stage.
3. Bound file size, dimensions and decoded bytes before decoding. Apply orientation and supply a live `Windows.Graphics.Imaging.SoftwareBitmap` in BGRA8. The example's local budget is 1–4096 pixels per side (up to 64 MiB of packed pixels, excluding stride and working memory). The caller must keep it unchanged and dispose it **after** the task settles.
4. Serialize work off the UI thread. Call `await Caption.DescribeAsync(gates, bitmap, token)` once. Invalidate the previous request and cancel on replacement or shutdown; await cleanup. Cancellation is cooperative. The adapter passes the token to both async operations, discards late completion and releases its buffer and generator. Before publishing, recheck the current selection, token and permissions together in the host.
5. Only `Outcome.Draft` carries text. Treat `Draft` as private, untrusted plain text. No automatic saving, copying, publishing, progress streaming or remote fallback. Keep bitmap, caption, exception details and result objects out of telemetry and serialization; record only `State` if authorized. `ToString()` returns the state; managed strings cannot guarantee secure erasure.

`GetReadyState()` gates each creation. `NotReady` leaves setup to a separate authorized workflow; this code never calls `EnsureReadyAsync`. Respect disabled, denied and moderated outcomes without retries or weaker filters. Route deployment or update issues to the administrator. Unsupported hardware, excess text, empty output or provider failure leave manual captioning available. A later explicit request probes again.

### Text generation with Phi Silica

**Phi Silica is being replaced.** Microsoft says [Aion Instruct replaces it](https://learn.microsoft.com/windows/ai/apis/phi-silica) on retail PCs in January 2027. We have not tested `TextDraft.cs` with either model. Check which model a PC uses before you rely on it, and start with reading text in pictures if you want something longer lasting.

Use stable Windows App SDK 2.6.4 or later for token-free access. The same package, `systemAIModels`, runtime, hardware, market and permission checks apply. Confirm availability separately for Phi Silica. Never infer language model readiness from caption readiness.

Call `await TextDraft.GenerateAsync(gates, prompt, token)` with explicitly submitted text. The local limit is 4096 UTF-16 code units; reject blank or NUL-containing prompts. The model's token budget is separate. `TooMuchText` asks the author to shorten the prompt without silently truncating it. `Unsupported` also covers unsupported or mismatched languages.

Each request creates a fresh model after a successful readiness check. The single-prompt overload keeps default filters and exposes no progress to the caller. Prompt or response moderation yields `Moderated`. Only `Complete` permits reading text. Incomplete responses, resource errors, Game Mode blocks and unknown statuses fail closed. Cancellation reaches creation and generation; the model is disposed before returning even on late completion. Apply the same serialization, cancellation and publication checks as for captions. Keep prompts and responses out of logs and offer manual editing on failure.

## Evidence and remaining qualification

Reviewed using Microsoft Learn on 2026-12-21: [Phi Silica access and integration](https://learn.microsoft.com/windows/ai/apis/phi-silica), [GenerateResponseAsync overloads](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.text.languagemodel.generateresponseasync?view=windows-app-sdk-2.0), [response statuses](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.text.languagemodelresponsestatus?view=windows-app-sdk-2.0) and [status handling](https://learn.microsoft.com/windows/ai/apis/language-model-best-practices). For status 10 the double follows Learn and cached 2.7.0 metadata (`InsufficientVideoRam`). Production treats unhandled states as failures.

Text qualification remains open: verify installed access, offline readiness, actual cancellation and disposal timing, prompt and response filtering, language coverage, accuracy and stale-result suppression with approved test inputs. No model ran here.

Microsoft Learn, checked 2026-12-21: [hardware matrix](https://learn.microsoft.com/windows/ai/apis/), [Image Description prerequisites, default filters and limitations](https://learn.microsoft.com/windows/ai/apis/image-description), [readiness](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.aifeaturereadystate?view=windows-app-sdk-2.0), [DescribeAsync](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.imagedescriptiongenerator.describeasync?view=windows-app-sdk-2.0), [result statuses](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.imagedescriptionresultstatus?view=windows-app-sdk-2.0).

Synthetic traces and compilation cannot establish activation, real cancellation timing, moderation behavior, caption accuracy or offline availability. Separately qualify the installed app on approved targets: missing model offline, provisioned restart offline, denial, component loss, rapid replacement and shutdown. Compare drafts against human descriptions of consented unseen photos and check for invented details and stale output. Verify privacy and network behavior independently. No such runtime checks were performed here.
