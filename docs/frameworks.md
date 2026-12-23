# Local AI integration and verification cookbook

Choose a [workload](workloads.md) and [deployment path](providers.md), then follow the recipe for the process that will run it. **These installed-host recipes are untested here.** Primary references reviewed 2026-12-21. Check the app's pinned versions, model rights and deployment target before adopting a recipe. Names such as `describe` and `cancel` below are proposed app operations.

## Reproduce a late result

1. Give each request an owner and a fresh ID. With a controllable test provider, start A and hold its completion. Cancel A, then select B. Invalidate A immediately and request provider cancellation where supported. If work is serialized, let B wait for A to drain.
2. Deliver A's success after cancellation. Repeat with a late error and with the owner closed. Check ownership **inside** the callback that applies the result. A must never replace B, clear B's busy state or surface an error after close. Only B may publish, once. Keep A's resources alive until its worker settles.
3. Repeat with the installed release on each target architecture, using public or synthetic fixtures. Test first launch offline with the model absent, then a cached run after approved setup. Preserve input and offer explicit recovery. Never silently download or send input to a remote service.

## WPF

**Read a receipt.** Own one [ScanSession](../examples/desktop-ocr/README.md) per view. Call `Clear()` on selection change before decoding, and on close. Reject a stale decode before `Replace`. Keep session access on the [WPF dispatcher](https://learn.microsoft.com/dotnet/desktop/wpf/advanced/threading-model); leave recognition to the adapter's worker.

**Check:** Launch through the installed shortcut. Verify [package identity](https://learn.microsoft.com/uwp/api/windows.media.ocr) in the process calling Windows.Media.Ocr. Without it, skip that adapter and keep manual entry available. With it, compare a printed `12.50` against the returned text, then change images during decode.

## WinUI 3

**Start a native Windows example.** The [Office guide](../examples/winui-local-ai/README.md) is the starting point for new native desktop samples in this repository. Keep `ISearch` independent of XAML. Replace the keyword service with an approved provider, leave controls and rendering on the UI thread and invalidate the previous request before cancellation. Check a delayed answer after changing the question, then close during startup. Existing WPF applications can reuse the same worker boundary without changing their presentation framework.

**Summarize a selection.** Give each window's view model its own request lifetime. Capture its dispatcher queue before starting the worker. On navigation, invalidate the ID and cancel generation. Post results via [DispatcherQueue.TryEnqueue](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.ui.dispatching.dispatcherqueue.tryenqueue); if it returns false, discard the update and finish cleanup on the service side.

**Check:** Launch the shipped package or unpackaged executable on a clean machine with its declared Windows App SDK dependencies. Close one of two windows mid-stream. The other must finish without receiving the closed window's tokens. Check that a rejected enqueue leaves no live request.

## WinForms

**Classify a file.** Let the form's click handler submit a bounded job. Post the label through [Control.BeginInvoke](https://learn.microsoft.com/dotnet/api/system.windows.forms.control.begininvoke) on the owning form. Cancel on close; handle loss of the window handle during posting and recheck the request inside the delegate. Never block the message loop waiting for the worker.

**Check:** Run the published build outside the source tree. In a test package omit the label map: disable classification and report the missing asset instead of guessing a label. Restore it and close the form during inference; verify clean exit.

## .NET MAUI

**Describe a photo.** Inject a shared `IPhotoDescriber` into the page model. Keep the Windows implementation in [Platforms/Windows](https://learn.microsoft.com/dotnet/maui/platform-integration/invoke-platform-code) and condition its package references and registration on the Windows target. Register an existing local provider or an unavailable implementation elsewhere. Cancel on page departure and keep authored descriptions intact.

**Check:** Inspect the Windows release for the required native binaries. Launch a second supported target without them. Navigate away and back during a request; verify that an unavailable provider leaves the original description editable and reopening starts a fresh request.

## .NET console

**Summarize notes from standard input.** Put the [notes adapter](../examples/foundry-local-notes/README.md) behind a command-scoped cancellation token. For embedded Foundry Local, check that the deployed account can read the approved model cache before consuming sensitive input. Keep progress on standard error. Buffer the summary until successful completion if another command will parse standard output.

**Check:** Pipe synthetic notes into the published executable. Interrupt after the first partial result. Expect a nonzero exit, no completed summary and no prompt text in diagnostics. Repeat under a fresh account with no cache; report the missing prerequisite without initiating acquisition.

## Electron

**Suggest alt text.** Expose `describe(assetId, requestId)` and `cancel(requestId)` through preload. In main, [validate the sending frame](https://www.electronjs.org/docs/latest/tutorial/security) and check asset and request ownership on every call. Run inference in a worker. Revoke jobs on navigation or destruction. The [image service example](../examples/electron-image-service/README.md) exercises simulated IPC.

**Check:** In the installed app verify the packaged preload, worker entry and native module load. Try cancelling another window's job; it must continue. Stop the worker mid-request and confirm a recoverable failure with no change to saved alt text.

## Tauri 2

**Index a document.** Expose narrow Rust commands for indexing and cancellation. Authorize the calling window, resolve an app-owned document ID and keep a per-owner job handle in Rust. For an existing sidecar, send cancellation to that job and discard unfinished index writes on exit.

**Check:** For `bundle.externalBin` entry `binaries/indexer`, check the [sidecar input](https://v2.tauri.app/develop/sidecar/) for an x64 MSVC build: `binaries/indexer-x86_64-pc-windows-msvc.exe`. Launch from the installer output. Test a build missing the helper at runtime: search must retain the previous complete index. Verify a denied window cannot start work.

## Flutter desktop

**Transcribe a clip.** Put `transcribe` and `cancel` behind a Dart service and a Windows plugin [method channel](https://docs.flutter.dev/platform-integration/platform-channels). Run decoding on a worker and invoke channels back to Dart on the platform thread. On disposal, cancel by ID and ignore subsequent partials. Settle each pending call once while the engine is attached.

**Check:** Launch the distributed Windows bundle with its plugin and model assets. Test a build without plugin registration: report transcription unavailable and retain playback. Reopen a clip during processing and verify partials arrive only for the new request.

## React Native Windows

**Label a photo.** Use the [React Native Windows](https://microsoft.github.io/react-native-windows/) module mechanism for the app's pinned architecture. Pass an opaque asset ID to a Windows native module, not a path supplied by JavaScript. Resolve it against the current selection, run classification off the calling thread and return a label and request ID. Detach listeners and invalidate jobs when the JS instance goes away.

**Check:** In a release build verify native registration, then remount the screen during classification. A new screen reusing the same asset must not receive the old label. Test missing native binaries separately from missing weights.

## Avalonia

**Search local notes.** Inject a search service into the view model. Keep Windows-only runtime loading behind that service. Query on a worker and publish a result snapshot on the [Avalonia UI dispatcher](https://docs.avaloniaui.net/docs/app-development/threading) only if the window and query still match.

**Check:** Open two windows, close the first during a query and verify the second can still use the shared index. Launch another supported OS build without Windows binaries to check the alternate service or explicit unavailable state.

## Blazor

**Summarize selected text.** Identify where the component runs. In [Blazor Hybrid](https://learn.microsoft.com/aspnet/core/blazor/hybrid/), inject a native .NET service and cancel on component disposal. For client-side WebAssembly, consider the [browser worker path](providers.md#when-the-model-or-host-narrows-the-choice). With interactive server rendering, a server service runs on the server. Do not send the selection there when the PC is the required boundary.

**Check:** Record which process receives synthetic text, including during prerendering. Navigate away while streaming. Verify no duplicate request on activation and no completion applied after disposal. If the server is remote, check that even the input event does not transmit the selection.

## WebView2

**Describe a selected image.** Choose between page-local inference and a host-owned worker. For the latter, follow [WebView2 security guidance](https://learn.microsoft.com/microsoft-edge/webview2/concepts/security): validate the source origin, operation, message size and asset ownership. Bind requests to the current document, revoke them on navigation and check the destination again before replying. Never expose a general file reader.

**Check:** Navigate to another document at the same origin while a result is pending. The new page must receive nothing. Verify an unapproved origin cannot start a job and that a missing WebView2 runtime has a separate diagnostic from a missing model.

## Node.js

**Stream a draft from a local service.** Keep endpoint selection in the trusted process. For an existing Ollama or LM Studio service, map the configured model to a verified local artifact. Normalize the chosen protocol's stream into draft fragments, completion and failure. Give each request its own cancellation handle and leave the shared server running.

**Check:** Split a multibyte character across two chunks and deliver two messages in one chunk. Verify the text appears once and in order. Disconnect before the completion marker; retain the editable draft and mark it incomplete. Cancel a second request while the first drains and verify each releases its own resources.

## Python

**Embed a batch.** Put a bounded admission queue ahead of an executor. Track the future and a stop flag per batch. [Future.cancel()](https://docs.python.org/3/library/concurrent.futures.html) can fail for a running call; check the flag between items, discard late vectors and release capacity only when the worker finishes.

**Check:** Run under the deployed interpreter and service account outside the checkout. Verify native imports and cache access. With one worker busy, cancel a queued batch and then the running batch. Deny cache writes in a test environment; expect a storage error and an unchanged active index.

## Native C++

**Run an ONNX classifier.** Let a worker own input storage and a separate `Ort::RunOptions` per run. Keep the session and options alive through completion. Where the pinned API supports it, request [SetTerminate](https://onnxruntime.ai/docs/api/c/struct_ort_1_1_run_options.html) from another thread. Sharing options could terminate other runs. Distinguish cancellation from unrelated runtime errors.

**Check:** Verify the installed DLL architecture and model path. For Windows ML, record the [runtime deployment mode](https://learn.microsoft.com/windows/ai/new-windows-ml/distributing-your-app). Exercise a missing optional provider and confirm the declared fallback or explicit unavailability. Cancel one of two independent runs; verify the other returns its expected label and drain both before unloading.

## Record the result

Use the [verification worksheet](../plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/references/verification.md). Record build, architecture, model revision, fixture, expected and observed output, cancellation timing, worker completion, fallback and remaining gaps. Report device placement separately; a correct label alone leaves placement unknown.
