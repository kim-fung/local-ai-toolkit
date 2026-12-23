# Review a synthetic receipt on Windows

**Experiment.** See [all examples](../README.md).

Compare the generated receipt with a deliberately imperfect practice draft. Change **19.9B** to **19.98**, check the merchant, date, currency and amounts, then confirm and choose **Export JSON**. Choose a new `.json` file in a writable local folder. The app does not import files, read the clipboard automatically or need a service. Use synthetic values only. Manual edits are exported as entered and are lost on close.

## Run offline

From this directory in PowerShell, with the .NET 11 Windows Desktop SDK and `Microsoft.Windows.SDK.NET.Ref` 10.0.26100.87 already cached (tested with SDK 11.0.101):

```powershell
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
dotnet restore --configfile NuGet.Config
dotnet build --no-restore
dotnet run --no-build
```

Package sources are cleared. Stop if prerequisites are missing. This WPF project uses the desktop drawing libraries for an opaque, in-memory sample, and links the existing [desktop-ocr](../desktop-ocr/README.md) sources. No packaging or settings changes are part of this example.

## What the checks mean

- **Read with OCR** explicitly requests classic `Windows.Media.Ocr` with `en-US`. The adapter checks the calling process's [package identity](https://learn.microsoft.com/uwp/api/windows.media.ocr) before using WinRT. Without identity, stay in manual mode. This does not tell you whether a recognizer is installed. Escape cancels; retry waits for the previous operation to drain.
- The adapter joins recognized lines with newlines. Review the selectable transcript before choosing **Replace fields**. The parser expects the merchant on its own first line and one labeled field per line. Flattened, incomplete or invalid results leave the current fields and confirmation untouched. Correct them manually using the receipt. A valid replacement clears confirmation.
- **Confidence:** the text-only contract provides no OCR score. The practice error is simulated, not a measured recognition result. Validation checks format and arithmetic, not accuracy. A balanced but incorrect receipt still needs visual review. The sample supports ISO dates, USD/CAD/EUR/GBP, and unsigned amounts up to eight whole digits plus two decimal digits with dot or comma. No grouping, tips, discounts or currency conversion.
- Any field change clears confirmation. Export creates a new file with `synthetic: true` and a `receipt` object containing only Merchant, Date, Currency, Subtotal, Tax and Total. No image, raw text, exception details or package name. Existing files are refused. A failed write could leave a partial new file; retry under another name.

## Exercise the running window

```powershell
dotnet bin/Debug/net11.0-windows10.0.26100.0/ReceiptReview.dll --check
```

Closing the check window before the assertions finish must return a nonzero exit code. To exercise that path, append `--close-early` after `--check` and expect exit 1.

This briefly opens the WPF window, tests validation, correction, confirmation invalidation, the real adapter gate, a simulated successful provider and create-only JSON round trip. It writes a synthetic window capture (`window-check.png`) or, if composition is unavailable, just the receipt (`sample-check.png`) in the build output. It does not capture the desktop. Exit 0 means these checks passed, **not** that native recognition succeeded. Look for the identity and scan line. In the unpackaged test process: `Identity: Missing; scan: Unavailable`. Recognition, accuracy, language support and native cancellation remain unverified. Check visual layout, keyboard navigation, assistive technology and the Save dialog interactively before relying on this example.
