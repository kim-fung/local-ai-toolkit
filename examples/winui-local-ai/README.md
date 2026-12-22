# Office guide · unpackaged WinUI 3

Try the same question with a curated keyword and a local embedding model. The result is a **verbatim sample notice**, not a generated answer. The window accepts only preset synthetic questions. No user documents, chat history, cloud fallback, model acquisition or registration.

## Build from an approved local feed

Use a trusted, writable checkout on fixed Windows x64 storage, without links. Tested on Windows build 26300 with PowerShell 7, x64 SDK **11.0.101** and .NET **11.0.1** already installed. This is [unpackaged WinUI](https://learn.microsoft.com/windows/apps/package-and-deploy/unpackage-winui-app): the **Windows App SDK** components are app-local (`WindowsAppSDKSelfContained`), not MSIX or a runtime installer. **.NET itself is framework-dependent**; no 11.0.1 self-contained runtime pack was staged. Keep the whole build folder in place. No clean-machine or distribution claim.

Review [feed.csv](feed.csv) for all eight required NuGet archives, exact sizes, SHA-256 and license locations. The following optional staging step copies **existing** approved archives only, not extracted package trees. Start with a new private `.local` folder; if a package is missing or unapproved, stop. Do not substitute versions, enable online sources or bypass signatures. From the checkout root:

```powershell
Set-Location examples/winui-local-ai
New-Item -ItemType Directory -Path .local/feed -Force | Out-Null
foreach ($item in Import-Csv feed.csv) {
    if ($item.archive -notmatch '^([a-z.0-9]+?)\.(\d+\.\d+\.\d+(?:\.\d+)?)\.nupkg$') { throw 'Unexpected archive' }
    $source = "$HOME/.nuget/packages/$($Matches[1])/$($Matches[2])/$($item.archive)"
    [IO.File]::Copy($source, (Join-Path $PWD ".local/feed/$($item.archive)"), $false)
}
pwsh -NoProfile -File build.ps1
# Continue only after a successful build.
& ./bin/Release/net11.0-windows10.0.26100.0/Desk.exe
```

Run the build as a separate process so its environment stays private. It verifies sizes, hashes (including the implicit Windows SDK reference pack not covered by the NuGet lock), and signatures with offline revocation, then runs `dotnet restore --locked-mode --configfile NuGet.Config --disable-build-servers` and `dotnet build -c Release --no-restore --disable-build-servers`. The source and package-folder guard checks `obj/project.assets.json` for `.local/feed` and `.local/packages` only. Trust the checkout and private cache; this does not protect against concurrent tampering. Online audit and live revocation are not performed. No packages or models belong in git.

## Try it

If you already built the app in this trusted checkout, open PowerShell 7 **at the repository root**. `./winai examples run winui` previews the action. `./winai examples run winui -RunLocal` launches the existing Release build. Review the build output before use. The launcher does not install dependencies or authenticate the executable.

1. Select the electric car question and **Find notice**. The keyword `charging` returns **Parking garage**. The pool question has no curated match. Switching questions clears previous results.
2. Only if already provisioned, select **Use cached MiniLM** and search again. The checkbox does not load anything. On search the worker verifies the files and ranks all three notices by cosine similarity. A top score below 0.30 yields no match. Similarity is not confidence: even an unrelated question can retrieve a notice. Check the text before relying on it.
3. **Cancel**, change the question or close to invalidate the request. A timeout or missing/invalid worker, model or runtime clears the result and offers a retry. Uncheck MiniLM for deterministic lookup; the app never silently substitutes it.

The optional path requires standard-location PowerShell 7, the above SDK/runtime, and existing `minilm.onnx` (90,405,214 bytes) and `vocab.txt` (231,508) in `$env:TEMP/windows-local-ai/models`. [Asset manifest](../pretrained/assets.json): pinned sentence-transformers/all-MiniLM-L6-v2, Apache-2.0 per card; review tokenizer provenance separately. [Runtime launcher](../ort-runtime.ps1): cached Microsoft.Windows.AI.MachineLearning 2.5.96 (Microsoft Windows ML Runtime terms, managed/native DLLs 242,632/23,579,512 bytes) and System.Numerics.Tensors 9.0.0 (MIT, 442,680 bytes). All five SHA-256 pins matched. The worker compiles locally, selects ORT 1.28.3 CPU, disables ORT telemetry and uses a private `.local/worker-*` copy. Normal exit cleans it; forced termination may leave copies. Review before removing abandoned folders with the app closed.

## Reuse and checks

Keep WinUI events and rendering in `App.xaml.cs`. Adapt `ISearch` in `Search.cs` rather than putting inference in a click handler. `Lookup` runs on the UI thread and invalidates request identity **before** signalling cancellation, so even a non-cooperative provider cannot overwrite a retry. The linked [transport](../knowledge-explorer/Semantic.cs) and [job](../knowledge-explorer/WorkerJob.cs) have no WPF dependency. They bound the worker to 45 seconds, cap pipes and validate score count and finiteness. `semantic.ps1` waits for job attachment, then runs the shared [worker](../knowledge-explorer/Worker.cs) and [encoder](../pretrained/Retrieval.cs). The transport resolves the script three directories above the executable; preserve the project output layout or replace this adapter. Do not expand to arbitrary inputs without redesigning consent, validation, matching and storage.

```powershell
pwsh -NoProfile -File test.ps1
pwsh -NoProfile -File test.ps1 -Semantic  # explicit opt-in; requires real ranking
```

Both open the native window, exercise controls and handlers, then close. They check ready, keyword hit, empty, delayed stale success after replacement, provider failure and recovery. The second also cancels a semantic request and requires a fresh real MiniLM hit. Inspect `guide.png` beside the executable (overwritten, app content only); a failed probe may leave `failure.txt`. These aren't physical keyboard, touch, screen reader, high contrast, scale or human acceptance tests.

**Observed 2026-12-21:** both passed; Release build had zero warnings/errors and 99,792,493 bytes before capture. Verified Microsoft author and NuGet.org repository signatures on the eight pre-existing archives (144,141,681 bytes total). App SDK components carry Microsoft Windows App SDK terms, SDK tools/reference packs Windows SDK terms and WebView2 its bundled license. Review terms before use or redistribution.
