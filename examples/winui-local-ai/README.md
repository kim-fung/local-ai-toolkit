# Office guide · unpackaged WinUI 3

**Featured example.** See [all examples](../README.md).

Try the same question with a curated keyword and a local embedding model. The result is a **verbatim sample notice**, not a generated answer. The window accepts only preset synthetic questions. No user documents, chat history, cloud fallback, model acquisition or registration.

## Build from an approved local feed

Use a trusted, writable checkout on fixed Windows x64 storage, without links. Tested on Windows build 26300 with PowerShell 7, x64 SDK **11.0.101** and .NET **11.0.1** already installed. This is [unpackaged WinUI](https://learn.microsoft.com/windows/apps/package-and-deploy/unpackage-winui-app): the **Windows App SDK** components are app-local (`WindowsAppSDKSelfContained`), not MSIX or a runtime installer. **.NET itself is framework-dependent**; no 11.0.1 self-contained runtime pack was staged. Keep the whole build folder in place. No clean-machine or distribution claim.

### Get the archives from nuget.org

If your organization allows nuget.org, preview the list and license locations, review them, then download. From the repository root:

```powershell
pwsh -NoProfile -File ./examples/winui-local-ai/get-feed.ps1
pwsh -NoProfile -File ./examples/winui-local-ai/get-feed.ps1 -Download
```

Behind a package proxy, add `-Source` with your feed's NuGet v3 index URL. Each file is kept only if its size and SHA-256 match [feed.csv](feed.csv). Existing files are never overwritten.

### If you cannot use nuget.org

**The checkout does not include the eight NuGet archives.** You can use an empty global cache if you have an approved offline bundle. Ask your package administrator for the exact original signed `.nupkg` files in [feed.csv](feed.csv) from an approved internal mirror or offline export. Alternatively, reuse already approved local NuGet cache files under `<package-id>/<version>/<archive>` (lowercase). Review provenance and the listed license locations before use. Extracted folders, repacked files and nearby versions are not substitutes.

If anything is missing or unapproved, stop and request the named archives. Do not add sources, download from arbitrary URLs, change the pins or skip signatures. **Without the feed**, try `./lait demo` then `./lait demo --run-local` from the repository root for [offline keyword search](../../README.md#try-offline-search-without-a-model) in PowerShell 7.4+ without WinUI, a model or a separate SDK.

### Check before building

1. In a trusted local checkout, manually create `examples/winui-local-ai/.local/feed` if absent. Copy **only** the eight approved archives directly into it, using the filenames in the CSV. Keep this folder private and ignored. Do not overwrite an existing feed; review any differences first.
2. From the repository root in **PowerShell 7.4+ on Windows**, run the read-only check:

```powershell
Set-Location examples/winui-local-ai
pwsh -NoProfile -File ./check-feed.ps1 -Directory "$PWD/.local/feed"
```

`-Directory` must name an explicitly authorized absolute folder on a fixed local drive. You can check a flat offline bundle first, but the build reads only `.local/feed`. No links, network drives, aliases or cloud placeholders. The check reads the manifest and probes only its eight names, comparing byte counts then SHA-256. It does not enumerate the directory, find caches, write files, install anything, contact providers or register sources. It reports archive names, not local paths.

**Exit 0** means `8/8` match, not that the SDK, signatures, licenses or absence of extra entries have been verified. **Exit 1** lists missing, unsafe, unreadable or mismatched files; request approved replacements and recheck. **Exit 2** means blocked input, directory or manifest; check the location and trusted checkout. A match depends on trusting `feed.csv` and is not protection against concurrent changes.

Only after exit 0, from the same example directory:

```powershell
pwsh -NoProfile -File build.ps1
# Continue only after a successful build.
& ./bin/Release/net11.0-windows10.0.26100.0/Desk.exe
```

Run the build as a separate process so its environment stays private. It verifies sizes, hashes (including the implicit Windows SDK reference pack not covered by the NuGet lock), and signatures with offline revocation, then runs `dotnet restore --locked-mode --configfile NuGet.Config --disable-build-servers` and `dotnet build -c Release --no-restore --disable-build-servers`. The source and package-folder guard checks `obj/project.assets.json` for `.local/feed` and `.local/packages` only. Trust the checkout and private cache; this does not protect against concurrent tampering. Online audit and live revocation are not performed. No packages or models belong in git.

## Try it

If you already built the app in this trusted checkout, open PowerShell 7 **at the repository root**. `./lait examples run winui` previews the action. `./lait examples run winui -RunLocal` launches the existing Release build. Review the build output before use. The launcher does not install dependencies or authenticate the executable.

1. Select the electric car question and **Find notice**. The keyword `charging` returns **Parking garage**. The pool question has no curated match. Switching questions clears previous results.
2. Only if already provisioned, select **Use cached MiniLM** and search again. The checkbox does not load anything. On search the worker verifies the files and ranks all three notices by cosine similarity. A top score below 0.30 yields no match. Similarity is not confidence: even an unrelated question can retrieve a notice. Check the text before relying on it.
3. **Cancel**, change the question or close to invalidate the request. A timeout or missing/invalid worker, model or runtime clears the result and offers a retry. Uncheck MiniLM for deterministic lookup; the app never silently substitutes it.

The optional path requires standard-location PowerShell 7, the above SDK/runtime, and existing `minilm.onnx` (90,405,214 bytes) and `vocab.txt` (231,508) in `$env:TEMP/local-ai-toolkit/models`. [Asset manifest](../pretrained/assets.json): pinned sentence-transformers/all-MiniLM-L6-v2, Apache-2.0 per card; review tokenizer provenance separately. [Runtime launcher](../ort-runtime.ps1): cached Microsoft.Windows.AI.MachineLearning 2.5.96 (Microsoft Windows ML Runtime terms, managed/native DLLs 242,632/23,579,512 bytes) and System.Numerics.Tensors 9.0.0 (MIT, 442,680 bytes). All five SHA-256 pins matched. The worker compiles locally, selects ORT 1.28.3 CPU, disables ORT telemetry and uses a private `.local/worker-*` copy. Normal exit cleans it; forced termination may leave copies. Review before removing abandoned folders with the app closed.

## Reuse and checks

Keep WinUI events and rendering in `App.xaml.cs`. Adapt `ISearch` in `Search.cs` rather than putting inference in a click handler. `Lookup` runs on the UI thread and invalidates request identity **before** signalling cancellation, so even a non-cooperative provider cannot overwrite a retry. The linked [transport](../knowledge-explorer/Semantic.cs) and [job](../knowledge-explorer/WorkerJob.cs) have no WPF dependency. They bound the worker to 45 seconds, cap pipes and validate score count and finiteness. `semantic.ps1` waits for job attachment, then runs the shared [worker](../knowledge-explorer/Worker.cs) and [encoder](../pretrained/Retrieval.cs). The transport resolves the script three directories above the executable; preserve the project output layout or replace this adapter. Do not expand to arbitrary inputs without redesigning consent, validation, matching and storage.

```powershell
pwsh -NoProfile -File test-feed.ps1  # synthetic temporary fixtures; no build or UI
pwsh -NoProfile -File test.ps1
pwsh -NoProfile -File test.ps1 -Semantic  # explicit opt-in; requires real ranking
```

Both `test.ps1` commands open the native window, exercise controls and handlers, then close. They check ready, keyword hit, empty, delayed stale success after replacement, provider failure and recovery. `-Semantic` also cancels a semantic request and requires a fresh real MiniLM hit. Inspect `guide.png` beside the executable (overwritten, app content only); a failed probe may leave `failure.txt`. These aren't physical keyboard, touch, screen reader, high contrast, scale or human acceptance tests.

**Observed 2026-12-21:** both passed; Release build had zero warnings/errors and 99,792,493 bytes before capture. Verified Microsoft author and NuGet.org repository signatures on the eight pre-existing archives (144,141,681 bytes total). App SDK components carry Microsoft Windows App SDK terms, SDK tools/reference packs Windows SDK terms and WebView2 its bundled license. Review terms before use or redistribution.
