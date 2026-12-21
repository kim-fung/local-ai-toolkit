# Integrate into the application

Read the relevant path only. Sources checked 2026-12-21. Verify the selected release, binding, region, target and installed artifacts before promising support. With no network, use installed metadata and these scoped checks. If a signature remains uncertain, state what to inspect and stop before guessing the call.

## Establish a safe change

Find the feature call site and follow it through registration, feature flags, workers and tests. Inspect package locks, SDK pins, OS targets, build scripts and distribution format. For a new project choose the smallest stack consistent with the audience and delivery model. Capture existing working behavior before changing dependencies.

1. Keep the existing service boundary. Pin only the required SDK, native payload, model, processor and labels. Use the project's existing dependency manager and lockfile conventions. Review the resulting dependency diff and native files in a **packaged** build on each architecture. Avoid mixing runtime generations.
2. Record source, revision, integrity, storage, license, update and rollback policy. Ask before downloading; disclose size and whether setup requires connectivity. Stage into temporary storage, verify before activation, retain a valid previous revision where permitted. Support progress, interrupted transfer and explicit repair. Never accept terms for the user.
3. Load asynchronously outside the UI path; reuse initialized sessions within supported concurrency. Bind output to the active request. On cancel, switch or close, invalidate late results, cancel supported operations and drain outstanding work before releasing buffers and sessions. Bound memory and retry counts. Preserve input on recoverable failure.

## Electron image understanding

Inspect `package.json`, the lockfile, build targets, renderer/preload boundary, existing image services and packaging exclusions. Find the consumer: alt text needs a description; searchable labels need classification; copying signs needs OCR. Ask one output question only if the consumer leaves this unclear.

For captions, first check the existing cross-platform provider. If none fits, compare a shared local vision-language model with a Windows-specific path. Consider [Image Description](https://learn.microsoft.com/windows/ai/apis/image-description) only after confirming eligible hardware, MSIX, capability declaration, region and the bridge in the actual build. For [Foundry Local vision](https://github.com/microsoft/foundry-local/tree/v2.5.0/samples/python/vision), verify image input in the selected **Node** binding and variant independently. A Python sample does not validate Electron. A shared [multimodal engine](https://github.com/ggml-org/llama.cpp/tree/master/tools/mtmd) may be simpler where every target needs the same behavior.

Keep privileged inference in a worker or existing app service. Expose a narrow request/cancel interface via the application's validated IPC boundary. Validate file access, type and decoded dimensions; cap concurrent work. Avoid arbitrary renderer-controlled paths or shell commands. Load Windows-only dependencies conditionally. Verify unpacked native modules, assets and startup in the installed app. Preserve existing Mac/Linux behavior. Check a text-free scene, a different action, corrupt input and denied model acquisition. [Microsoft's Electron classification sample](https://learn.microsoft.com/windows/apps/dev-tools/winapp-cli/guides/electron-js-winml) cannot demonstrate captioning or NPU use.

## Windows desktop OCR and built-in features

Preserve WPF, WinForms or WinUI. For the [stable Windows AI Text Recognition path](https://learn.microsoft.com/windows/ai/apis/text-recognition), check eligible Copilot+ NPU hardware, OS and SDK, runtime identity, [manifest and readiness](https://learn.microsoft.com/windows/ai/apis/get-started) including `systemAIModels`. Check API availability before invoking it. Distinguish acquirable from denied or unsupported. Obtain permission before acquisition; inspect its result and recheck readiness before creating the recognizer. Keep synchronous image operations off the UI thread. Do not assume stable CPU OCR from experimental device selection.

For a broader fleet evaluate [Windows.Media.Ocr](https://learn.microsoft.com/uwp/api/windows.media.ocr) separately. Desktop support requires package identity. In the installed process confirm requested language among [available recognizers](https://learn.microsoft.com/uwp/api/windows.media.ocr.ocrengine), `IsLanguageSupported`, non-null `TryCreateFromLanguage` and matching `RecognizerLanguage`. Check both dimensions against `MaxImageDimension`, recognize a decoded `SoftwareBitmap` with `RecognizeAsync` and present the actual result text. Handle blank scans without inventing values. Make copying explicit. If identity cannot change, compare an existing provider or a licensed local [OCR engine](https://github.com/tesseract-ocr/tesseract) with language data. Never turn a framework migration into a prerequisite for OCR.

## Local generation, speech and retrieval

For [Foundry Local](https://github.com/microsoft/foundry-local/releases/tag/v2.5.0), distinguish a native SDK session from an optional service. Do not mix the unified 2.x recipe with earlier separate WinML packages. Resolve task and actual model variant, verify processor and provider dependencies, check local readiness, provision approved missing assets, load, open the appropriate session and handle streaming, terminal status and disposal. Catalog or provider setup can require network even with cached weights. Keep user histories separate. Validate tool arguments and authorization before effects.

For summaries check input limits and preserve names, amounts and negation. For transcription distinguish live and recorded contracts, locale, audio format and partial vs final results. For search, pin query/document encoders, normalization, chunking and metric. Equal vector dimensions do not prove compatibility. Rebuild a separate index if the vector space changes; enforce current authorization on results and rollback copies.

## ONNX and other platforms

Freeze preprocessing, shapes, types, labels, postprocessing and trusted expected outputs. Match [the Windows ML package to its bundled runtime](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions) or check the independent runtime binding. Check operator support and dynamic ranges. Keep a CPU reference for correctness where feasible. Verify installed vs downloadable providers before selection. Recheck accuracy after conversion, compiling or quantization. A benchmark of a different graph or cache cannot qualify the shipped asset.

Preserve Tauri's native command boundary or Flutter's plugin/FFI boundary where present. Check binding availability for each platform, asset paths, ownership of native memory and cancellation. For segmentation, test the mask against labeled regions; for editing, preserve unaffected pixels and undo. A generated reconstruction cannot certify redaction.
