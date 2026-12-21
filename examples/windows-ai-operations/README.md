# Draft a private caption for a selected photo

Use [Caption.cs](Caption.cs) in an existing packaged C# desktop app when someone wants a short, editable description of an ordinary photo. A generated caption can invent details. Require review before use. Keep manual authoring available, especially for sensitive imagery. Avoid medical, legal or financial decisions. For exact transcription see [desktop OCR](../desktop-ocr/).

## Run offline from the repository root

```powershell
pwsh -NoProfile -File examples/windows-ai-operations/check.ps1
pwsh -NoProfile -File examples/windows-ai-operations/check.ps1 -Inspect
```

Windows, PowerShell 7 and an existing .NET SDK 11.0.101 with .NET 11 references and runtime under Program Files. No project restore, package dependencies for the synthetic suite, images, device probes or model calls. The runner compiles into a unique temporary directory and removes it on exit.

- **Default:** compiles the adapter together with [synthetic doubles](Checks.cs). Checks exact call order, gate failures, invalid inputs, every documented readiness and result state plus unknown values, provider failures, late cancellation, token forwarding, disposal, borrowed bitmap ownership and suppression of private text. Only the synthetic executable runs. Never define `SYNTHETIC` in the app.
- **`-Inspect`:** separate compile only, excluding doubles. Reads cached Windows SDK .NET 10.0.26100.87 and Windows App SDK AI 2.7.0 projections (including ContentSafety) in `$HOME/.nuget/packages`. Missing pinned compiler or projections yield exit 2. No acquisition. On 2026-12-21 the default passed 34 cases; inspection compiled with .NET refs 11.0.1 and five CS1701 assembly unification warnings. Rebuild against the app's resolved stable packages and runtime before use.

## Installed host contract

Bring only `Caption.cs` into the optional Windows AI adapter. Keep activation or assembly-load failures outside the main workflow. Supply `Gates` from trusted checks on each request; the fragment does **not** inspect the machine. Leave unknown fields false. An all-true test fixture is never deployment evidence.

1. **PackagedProcess:** require MSIX and verify package identity in the process doing the work. **ManifestVerified:** inspect the shipped manifest for `systemai:Capability` named `systemAIModels` and applicable `TargetDeviceFamily` `MaxVersionTested` at least `10.0.26226.0`. Keep the app's minimum OS decision separate. **RuntimeInitialized:** confirm the matching stable Windows App SDK runtime and projection are loaded. See [setup and process checks](../../plugins/windows-local-ai/skills/windows-local-ai/references/windows-ai-apis.md).
2. **QualifiedDeviceAndMarket:** validate a serviced Windows 11 Copilot+ PC with supported NPU and market. Learn lists China as unavailable and no CPU or GPU path for this operation. **PolicyAllows:** require permitted local processing and explicit selection. Honor denial at any stage.
3. Bound file size, dimensions and decoded bytes before decoding. Apply orientation and supply a live `Windows.Graphics.Imaging.SoftwareBitmap` in BGRA8. The example's local budget is 1–4096 pixels per side (up to 64 MiB of packed pixels, excluding stride and working memory). The caller must keep it unchanged and dispose it **after** the task settles.
4. Serialize work off the UI thread. Call `await Caption.DescribeAsync(gates, bitmap, token)` once. Invalidate the previous request and cancel on replacement or shutdown; await cleanup. Cancellation is cooperative. The adapter passes the token to both async operations, discards late completion and releases its buffer and generator. Before publishing, recheck the current selection, token and permissions together in the host.
5. Only `Outcome.Draft` carries text. Treat `Draft` as private, untrusted plain text. No automatic saving, copying, publishing, progress streaming or remote fallback. Keep bitmap, caption, exception details and result objects out of telemetry and serialization; record only `State` if authorized. `ToString()` returns the state; managed strings cannot guarantee secure erasure.

`GetReadyState()` gates each creation. `NotReady` leaves setup to a separate authorized workflow; this code never calls `EnsureReadyAsync`. Respect disabled, denied and moderated outcomes without retries or weaker filters. Route deployment or update issues to the administrator. Unsupported hardware, excess text, empty output or provider failure leave manual captioning available. A later explicit request probes again.

## Evidence and remaining qualification

Microsoft Learn, checked 2026-12-21: [hardware matrix](https://learn.microsoft.com/windows/ai/apis/), [Image Description prerequisites, default filters and limitations](https://learn.microsoft.com/windows/ai/apis/image-description), [readiness](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.aifeaturereadystate?view=windows-app-sdk-2.0), [DescribeAsync](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.imagedescriptiongenerator.describeasync?view=windows-app-sdk-2.0), [result statuses](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.imagedescriptionresultstatus?view=windows-app-sdk-2.0).

Synthetic traces and compilation cannot establish activation, real cancellation timing, moderation behavior, caption accuracy or offline availability. Separately qualify the installed app on approved targets: missing model offline, provisioned restart offline, denial, component loss, rapid replacement and shutdown. Compare drafts against human descriptions of consented unseen photos and check for invented details and stale output. Verify privacy and network behavior independently. No such runtime checks were performed here.
