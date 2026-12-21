# Read printed text from an open desktop image

Use this source example to add **Read text** to an existing WPF window. It returns plain text for review, not receipt fields, confidence scores or a verified transcription. If text is already selectable, use normal Copy instead.

## Connect the application

1. Include **only** `ScanSession.cs` and `WindowsOcr.cs` in the app (C# 12+, nullable enabled). Keep WPF and a Windows SDK target such as `net11.0-windows10.0.26100.0`. `Checks.csproj` is a portable test runner, not an application dependency. Use an already approved installed entry point with [package identity in the process doing OCR](https://learn.microsoft.com/uwp/api/windows.media.ocr). For an identity-free process keep manual entry; do not try this route or silently change packaging.
2. Own one `new ScanSession(WindowsOcr.RecognizeAsync)` per view. Access it **only on the WPF dispatcher**. The Windows adapter does setup and recognition on a worker. The session resumes on the captured context; it is not a concurrent collection or a property-notification framework.

   ```csharp
   int w = gray.PixelWidth, h = gray.PixelHeight;
   if (!GrayImage.Fits(w, h)) {
   } else {
       byte[] rows = new byte[w * h];
       gray.CopyPixels(rows, w, 0);
       scan.Replace(w, h, rows);
   }
   ```

   The session snapshots at most 8 MiB (1–4096 pixels per side, at most 8,388,608 pixels). This is not a total memory limit: conversion and native copies need additional space. The adapter also enforces `OcrEngine.MaxImageDimension`. Keep the original image visible on rejection or decode failure.
4. Use an explicit OCR language tag, for example `en-US`. Each attempt checks process identity, API availability, [installed recognizer languages](https://learn.microsoft.com/uwp/api/windows.media.ocr.ocrengine), engine creation and the selected language. No profile fallback or component acquisition. On language change reset the session with the current image before accepting another command.
5. In the async command handler use `var work = scan.ReadAsync(tag); Refresh(); await work; Refresh();`. Have `Refresh` read **current** `State`, `Text` and `CanCopy`, notify bindings and update command availability. Never restore a cached completion. Call `Refresh()` after selection changes and `scan.Cancel()` too. Cancellation invalidates the attempt immediately; native work may still finish, and its bitmap is held until the await completes. A new attempt can overlap that cleanup.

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

Do not log pixels, recognized text or raw exception details. Clearing drops references, not a guarantee of memory erasure. No clipboard, file, network or settings operation is part of recognition.

## Offline evidence

From the repository root with PowerShell 7 and .NET SDK 11.0.101:

```powershell
pwsh -NoProfile -File examples/desktop-ocr/check.ps1
pwsh -NoProfile -File examples/desktop-ocr/check.ps1 -Inspect
```

The first builds with cleared package sources and an empty locked dependency graph. Synthetic checks cover late completion after replacement, duplicate requests, snapshot isolation, cancellation, blank text, readiness and language errors, failure, retry, bounds and copy eligibility. A source-name check guards against direct clipboard calls; it does not observe the clipboard.
