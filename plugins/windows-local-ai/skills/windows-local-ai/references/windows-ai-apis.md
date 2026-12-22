# Windows AI APIs: choose and verify one local operation

Check provisioning first. For frozen weights consider app distribution. Copy selectable text directly.

**Documentation snapshot: 2026-12-21** (access date for all links). Production baseline: [Windows App SDK 2.7.2 stable](https://learn.microsoft.com/windows/apps/windows-app-sdk/downloads). Check the app's resolved package, runtime, architecture and [stable release notes](https://learn.microsoft.com/windows/apps/windows-app-sdk/release-notes/windows-app-sdk-2-0?pivots=stable) before using newer members. Keep [2.7.1-experimental](https://learn.microsoft.com/windows/apps/windows-app-sdk/release-notes/windows-app-sdk-2-0?pivots=experimental) in a separate test build. Stable means the API shipped, not that a model is present or permitted.

## Copy receipt text in an existing WPF app

Compilation only: cached AI 2.7.0 and Windows SDK 10.0.26100.87, with assembly warnings. Rebuild against resolved versions and test recognition.

Keep WPF. Distinguish text, no-text, unavailable, invalid-input, cancelled and failed outcomes. Validate currency, locale-specific decimals, line-item arithmetic and subtotal versus total. Require human confirmation before saving.

| Target | First candidate to qualify |
|---|---|
| Managed Copilot+ fleet, package identity and no suitable incumbent | Evaluate stable Windows AI `TextRecognizer` first. Confirm script, readiness and accuracy even for plain text. Compare classic OCR if provisioning, deployment effort or measured quality changes the decision. |
| Conventional PCs alone or mixed with Copilot+ PCs | Evaluate classic OCR with identity and installed languages on each device class. Do not infer stable CPU support for the modern API. |
| Identity forbidden | Neither desktop path qualifies. Preserve manual entry or assess a licensed app-owned engine. Never silently change the installer. |
| Existing output meets the contract | Keep the incumbent unless a specific benefit justifies migration. |

1. **Check the actual process.** Launch through the supported installed entry point. In the process doing OCR, call [GetCurrentPackageFullName](https://learn.microsoft.com/windows/win32/api/appmodel/nf-appmodel-getcurrentpackagefullname) with zero length and a null buffer. `ERROR_INSUFFICIENT_BUFFER` gives the required size; allocate and call again, requiring success. `APPMODEL_ERROR_NO_PACKAGE` means no identity. Treat other errors as unknown. Record only the outcome. A project manifest or installed runtime alone proves nothing. Use an approved MSIX deployment; changing identity requires approval.
2. **Bind without migrating UI.** For modern .NET WPF, use a [Windows target framework](https://learn.microsoft.com/windows/apps/desktop/modernize/winrt-apis-desktop-apps) exposing the needed Windows SDK contracts (for example `net10.0-windows10.0.19041.0` for classic OCR on .NET 10). Keep the project's .NET version and `UseWPF`. Check the OS type and method before calling classic WinRT, for example `ApiInformation.IsTypePresent("Windows.Media.Ocr.OcrEngine")` and `IsMethodPresent` for `RecognizeAsync`. Modern OCR additionally needs the matching Windows App SDK projection and initialized runtime. Isolate optional bindings so load or activation failure leaves the viewer usable.
3. **Decode once.** Validate the selected file, dimensions and decoded byte budget before allocating. Apply orientation and decode to `Windows.Graphics.Imaging.SoftwareBitmap`, not a WPF `BitmapSource`. Reject corrupt or oversized input with a specific correction. Keep the bitmap alive through recognition, then dispose it. Never forward a failed scan to a remote service.

Both fragments use cancellable asynchronous recognition on a worker with `CancellationToken token`. Join lines explicitly: aggregate `Text` need not preserve breaks.

### Classic: inbox Windows 10+ WinRT, no Copilot+ requirement

[Desktop identity rule](https://learn.microsoft.com/uwp/api/windows.media.ocr) · [OcrEngine contract](https://learn.microsoft.com/uwp/api/windows.media.ocr.ocrengine). No modern model acquisition. Choose `Windows.Globalization.Language` explicitly from `AvailableRecognizerLanguages`, not profile order. Import LINQ and `using Windows.Media.Ocr;`:

```csharp
if (bitmap.PixelWidth > OcrEngine.MaxImageDimension ||
    bitmap.PixelHeight > OcrEngine.MaxImageDimension)
    throw new ArgumentException("Crop or resize the scan.");
if (!OcrEngine.IsLanguageSupported(language))
    throw new NotSupportedException("OCR language unavailable.");
var engine = OcrEngine.TryCreateFromLanguage(language);
if (engine is null || !string.Equals(engine.RecognizerLanguage.LanguageTag,
    language.LanguageTag, StringComparison.OrdinalIgnoreCase))
    throw new NotSupportedException("Requested OCR language not selected.");
token.ThrowIfCancellationRequested();
var result = await engine.RecognizeAsync(bitmap).AsTask(token);
token.ThrowIfCancellationRequested();
return string.Join(Environment.NewLine, result.Lines.Select(line => line.Text));
```

Map adapter errors. Identify missing OCR language components, obtain approval for provisioning and re-enumerate after repair. Display language doesn't prove support.

### Modern: stable TextRecognizer, Copilot+ NPU baseline

Apply modern gates below. Test script support independently of classic languages. Compare the [synchronous walkthrough](https://learn.microsoft.com/windows/ai/apis/text-recognition) with the [async overload](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.textrecognizer.recognizetextfromimageasync?view=windows-app-sdk-2.0). Import `Microsoft.Windows.AI`, `Microsoft.Windows.AI.Imaging`, `Microsoft.Graphics.Imaging` and `System.Text`.

```csharp
if (TextRecognizer.GetReadyState() != AIFeatureReadyState.Ready)
    throw new InvalidOperationException("Recognizer no longer ready.");
token.ThrowIfCancellationRequested();
using var recognizer = await TextRecognizer.CreateAsync().AsTask(token);
token.ThrowIfCancellationRequested();
using var input = ImageBuffer.CreateForSoftwareBitmap(bitmap);
token.ThrowIfCancellationRequested();
var result = await recognizer.RecognizeTextFromImageAsync(input).AsTask(token);
token.ThrowIfCancellationRequested();
var text = new StringBuilder();
foreach (var line in result.Lines)
{
    token.ThrowIfCancellationRequested();
    if (text.Length != 0) text.Append('\n');
    text.Append(line.Text);
}
return text.ToString();
```

Calibrate `MatchConfidence` before flagging uncertainty. Exclude explicit [CPU/NPU selection](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.textrecognizer.createasync) and experimental options from stable builds.

### Deliver and test the result

Serialize work, invalidate the previous request on selection change or cancellation, and clear stale Copy state. Cancel pending operations where supported. Let non-interruptible work finish safely; on the WPF dispatcher publish only the current, uncancelled result. Whitespace means “No text found,” not a retry. Expose keyboard-accessible status, Cancel and explicit Copy of the displayed text. Respect clipboard history and sync policy; block Copy if required protections aren't available. Keep scans and text out of diagnostics.

On provider loss, recheck once and offer an already qualified local alternative only if it preserves the required output. Never retry cancellation or bypass denial. Otherwise retain the image, explain the missing prerequisite and offer manual entry.

Test each route separately in the installed app. Compare displayed **and copied** text on two unseen receipts against independently transcribed merchant, date and total, including punctuation. Try blank, corrupt and oversized images, repeated scans, rapid replacement, keyboard-only use and cancellation. Verify no stale copy or late overwrite. Test clean offline launch, provisioned offline restart, component loss and recovery after authorized repair. A usable fallback doesn't satisfy promised first-run offline OCR. Record build, OS, route, language, readiness and results separately; don't infer accelerator use from inventory.

## Modern gates before creating a session

- Check [hardware per operation](https://learn.microsoft.com/windows/ai/apis/), market, policy and installed build. For Copilot+ validation start with serviced Windows 11 25H2 **26200.7309+** per [troubleshooting](https://learn.microsoft.com/windows/ai/apis/troubleshooting), not a universal minimum. An enumerated NPU isn't sufficient.
- With runtime identity, follow [manifest setup](https://learn.microsoft.com/windows/ai/apis/get-started): declare `xmlns:systemai="http://schemas.microsoft.com/appx/manifest/systemai/windows10"` on `Package`, append `systemai` to `IgnorableNamespaces`, and add `<systemai:Capability Name="systemAIModels"/>` under `Capabilities`. Check the **built** `TargetDeviceFamily.MaxVersionTested` is at least `10.0.26226.0`; don't substitute this for `MinVersion`.
- Apply the acquisition steps only to features that require provisioning. **VideoScaler readiness is optional**; it never downloads a model and its CPU advice is not an eligibility gate. For provisionable features, probe the feature or factory's [GetReadyState](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.aifeaturereadystate). Only for acquirable `NotReady`, explain network and storage needs and obtain consent before `await TextRecognizer.EnsureReadyAsync()` or its feature equivalent. Require `Status == AIFeatureReadyResultState.Success`, then recheck `Ready`. Offline or failed? Report the missing component; no download loop. Respect `DisabledByUser`; fix `CapabilityMissing` in packaging. Separate `OSUpdateNeeded` from incompatible hardware or unsupported systems. Stop on unknown states. Handle creation failure even after readiness and release sessions after use.

## Other operations: match the output, not just the device

- **[LanguageModel](https://learn.microsoft.com/windows/ai/apis/phi-silica), stable.** Phi Silica: Copilot+ NPU, unavailable in China. No language-model access token from 2.6.4. GPU support shipped in 2.7.0 but the GPU setup guide specifies Insider Experimental build 26300.8553+, Developer Mode, manufacturer drivers and a supported RTX 30 series or Radeon RX 9060 series or newer with at least 6 GB VRAM. Never change settings or drivers without approval. Don't promise retail GPU or CPU fallback. Microsoft's Aion Instruct schedule specifies a controlled Insider rollout in December 2026 and retail replacement of Phi Silica in January 2027. Verify the active model and version, requalify outputs and retrain affected adapters; never infer rollout from dates or change registry settings. Budget history with `GetUsablePromptLength` (an index), stream `GenerateResponseAsync` provisionally and check final status. Distinguish blocked, incomplete and successful output.
- **[Text helpers](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.text), stable, same gates.** Use `TextSummarizer` for condensation, `TextRewriter` for tone and `TextToTableConverter` for rows. Check facts and negations. For [structured JSON](https://learn.microsoft.com/windows/ai/apis/phi-silica-structured-output) (2.3.1+), supply an object schema to `GenerateStructuredJsonResponseAsync`, check status and validate values against originals. Keep embedding vectors in the same `GetVectorSpaceId`; rebuild on change. Exclude experimental prompt compression.
- **[Still images](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging), stable core, Copilot+ NPU.** For [captions](https://learn.microsoft.com/windows/ai/apis/image-description) outside China, check the MSIX app's `ImageDescriptionGenerator` readiness independently of OCR. Create the generator, call `DescribeAsync` with the image buffer, accessible mode and content filters, and check status before display. Test objects and spatial relationships on a text-free photo. If unavailable, offer authored alt text, not OCR. `ImageScaler` sharpens up to 8× per axis; don't treat inferred details as evidence. `ImageObjectExtractor` takes point or rectangle hints and returns a binary Gray8 mask (255 selected). `ImageObjectRemover` reconstructs masked areas, not secure redaction. Exclude experimental foreground matting and image generation.
- **[VideoScaler](https://learn.microsoft.com/windows/ai/apis/video-super-resolution), stable 2.2.0, CPU from 2.3.1.** Attempt creation on supported configurations. Handle creation and processing failures independently. Reuse one scaler per stream, supply output frames and measure deadline misses and dropped frames. Default selection at creation prefers NPU, compatible GPU, then CPU; don't assume live switching. Explicit scenario controls are experimental.
- **[Speech recognition](https://learn.microsoft.com/windows/ai/apis/speech-recognition), experimental only; no production or Store release.** Windows 11 24H2+, automatic selection: NPU on Copilot+ PCs, CPU on conventional devices with consent for first acquisition. No GPU or selectable CPU fallback on Copilot+. Check `SpeechRecognitionModelFactory.Default` readiness before creation. Use `BatchRecognition` for files or `StreamingRecognition` for live phrases; commit final phrases only. Verify locale, microphone permission, silence and stop behavior. Keep typed input available.
- **[App Content Search](https://learn.microsoft.com/windows/ai/apis/app-content-search), stable 2.5.1+, restricted.** Obtain its own Limited Access Feature token. Query app-owned indexed content for identifiers and regions, not desktop history. Check semantic/OCR eligibility separately. Define deletion before persisting an index. Exclude potentially personal, sensitive or confidential documents, including private receipts. An access token does not grant permission to index user data.
