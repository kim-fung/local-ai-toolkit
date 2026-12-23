# Read printed text from an open desktop image

**Experiment.** See [all examples](../README.md).

Use this source example to add **Read text** to an existing WPF window. It returns plain text for review, not receipt fields, confidence scores or a verified transcription. If text is already selectable, use normal Copy instead.

## Connect the application

1. Include **only** `ScanSession.cs` and `WindowsOcr.cs` in the app (C# 12+, nullable enabled). Keep WPF and a Windows SDK target such as `net11.0-windows10.0.26100.0`. `Checks.csproj` is a portable test runner, not an application dependency. Use an already approved installed entry point with [package identity in the process doing OCR](https://learn.microsoft.com/uwp/api/windows.media.ocr). For an identity-free process keep manual entry; do not try this route or silently change packaging.
2. Own one `new ScanSession(WindowsOcr.RecognizeAsync)` per view. Access it **only on the WPF dispatcher**. The Windows adapter does setup and recognition on a worker. The session resumes on the captured context; it is not a concurrent collection or a property-notification framework.
3. Call `scan.Clear()` immediately when selection changes, before any asynchronous decode, and on close. Reject late decodes using the view's selection generation. Validate the file and decoded budget before allocation. Supply an oriented, opaque WPF `BitmapSource` converted to `PixelFormats.Gray8`, with no row padding. For example, given `gray` in that format:

   ```csharp
   int w = gray.PixelWidth, h = gray.PixelHeight;
   if (!GrayImage.Fits(w, h)) {
       scan.Replace(w, h, []); // InvalidImage, no buffer allocation
   } else {
       byte[] rows = new byte[w * h];
       gray.CopyPixels(rows, w, 0);
       scan.Replace(w, h, rows);
   }
   ```

   The session snapshots at most 8 MiB (1–4096 pixels per side, at most 8,388,608 pixels). This is not a total memory limit: conversion and native copies need additional space. The adapter also enforces `OcrEngine.MaxImageDimension`. Keep the original image visible on rejection or decode failure.
4. Use an explicit OCR language tag, for example `en-US`. Each attempt checks process identity, API availability, [installed recognizer languages](https://learn.microsoft.com/uwp/api/windows.media.ocr.ocrengine), engine creation and the selected language. No profile fallback or component acquisition. On language change reset the session with the current image before accepting another command.
5. In the async command handler use `var work = scan.ReadAsync(tag); Refresh(); await work; Refresh();`. Have `Refresh` read **current** `State`, `Text`, `IsBusy`, `CanRead` and `CanCopy`, notify bindings and update command availability. Never restore a cached completion. Call `Refresh()` after selection changes and `scan.Cancel()` too. Keep the original handler awaiting its task so it refreshes command availability when the provider exits.

### One operation per session, no waiting list

Cancel immediately prevents delivery of both text and errors. It requests cancellation but does not free the slot. The provider must keep its task alive through native completion and bitmap disposal. While that task drains, `ReadAsync` returns immediately without starting or queuing anything. Replacing the image updates the selection, not the running operation. Only the in-flight snapshot and the latest selection need to be retained by the session.

Enable Read and Retry only when `CanRead` is true, **not** from `Ready` or `Cancelled` alone. When `IsBusy` is true but `State` is no longer `Reading`, announce “Waiting for the previous scan to stop.” Allow selection changes and manual entry. After completion, enable an explicit read of the current image; nothing restarts automatically. If a provider never returns, the session stays busy rather than starting overlapping work. Reuse the same session across replacements and retries.

## Keyboard and recovery contract for the host

Offer labeled, tab-reachable Read text, Cancel, Retry and Copy controls with visible focus. Announce status changes without stealing focus. Keep Cancel reachable during `Reading` (for example Escape); disable duplicate reads and Copy. After cancellation or failure, return focus to an available action. Retry explicitly on the retained image.

| State | What to show or do |
| --- | --- |
| NoImage / Ready | Select a scan / Read text. |
| Success | Show selectable text for review. Only a user Copy action may read the **current** text after rechecking `CanCopy`. On clipboard failure retain text and offer Copy again. |
| Empty | No printed text found. Check contrast or orientation, or choose another image. |
| InvalidImage | Crop or resize and reselect a valid scan. |
| LanguageUnavailable | Name the requested tag. Choose an installed OCR language or retry after approved provisioning. |
| Unavailable | Check the installed app's identity and Windows OCR availability. Keep manual entry available. |
| Failed / Cancelled | Explain that reading failed or stopped; offer Retry without reopening the image. |

Before WinRT access, the adapter calls [GetCurrentPackageFullName](https://learn.microsoft.com/windows/win32/api/appmodel/nf-appmodel-getcurrentpackagefullname) with zero length and a null buffer. Only an insufficient-buffer response with a [valid size](https://learn.microsoft.com/windows/win32/appxpkg/identity-constants) followed by a successful, matching fill permits OCR. `APPMODEL_ERROR_NO_PACKAGE` means missing identity; unexpected responses mean unknown, not proof that the app is unpackaged. Both stop the scan as `Unavailable` and retain the image.

Do not log package names, pixels, recognized text or raw exception details. Clearing drops references, not a guarantee of memory erasure. No clipboard, file, network or settings operation is part of recognition.

## Offline evidence

From the repository root with PowerShell 7 and .NET SDK 11.0.101:

```powershell
pwsh -NoProfile -File examples/desktop-ocr/check.ps1
pwsh -NoProfile -File examples/desktop-ocr/check.ps1 -Inspect
```

The first builds with cleared package sources and an empty locked dependency graph. A fake identity query checks both calls, invalid lengths, missing identity and unsupported responses without invoking Windows. A cancellation-ignoring synthetic provider holds completion while the checks issue 1,000 cancel/retry cycles. They check that no second call starts, no retry waits or runs automatically, late success and failure are discarded, and explicit retry works after release. Other checks cover replacement, duplicate requests, snapshot isolation, blank text, readiness and language errors, failure, bounds and copy eligibility. A source-name check guards against direct clipboard calls; it does not observe the clipboard.

`-Inspect` additionally compiles both service files against local .NET 11 references and the default user cache's `microsoft.windows.sdk.net.ref/10.0.26100.87/lib/net9.0` projections. Missing prerequisites return 2. The raw compiler reports CS1701 for older framework references; the check leaves these warnings visible. Do not distribute the inspection DLL. Neither check runs Windows OCR, builds the WPF host, proves runtime binding, identity, language availability, accuracy, cancellation timing or offline behavior of the installed app, or verifies keyboard, accessibility, clipboard or human acceptance.
