# Integrate into the application

Read the relevant path only. Sources checked 2026-12-21. Verify the selected release, binding, region, target and installed artifacts before promising support. With no network, use installed metadata and these scoped checks. If a signature remains uncertain, state what to inspect and stop before guessing the call.

## Establish a safe change

Trace the feature through registration, flags, workers and tests. Check locks, SDK pins, OS targets, builds and packaging. Capture baseline behavior.

**New project:** confirm stack and destination. Scaffold in an empty directory without implicit restore. Start with one runnable action, a provider interface, a deterministic fake and tests for success, cancellation and missing assets. Document build and run steps. Keep models and private inputs outside source control. Add real inference separately.

1. Keep the existing service boundary. Pin only the required SDK, native payload, model, processor and labels. Use the project's existing dependency manager and lockfile conventions. Review the resulting dependency diff and native files in a **packaged** build on each architecture. Avoid mixing runtime generations.
2. Record source, revision, integrity, storage, license, update and rollback policy. Ask before downloading; disclose size and whether setup requires connectivity. Stage into temporary storage, verify before activation, retain a valid previous revision where permitted. Support progress, interrupted transfer and explicit repair. Never accept terms for the user.
3. Load asynchronously outside the UI path; reuse initialized sessions within supported concurrency. Bind output to the active request. On cancel, switch or close, invalidate late results, cancel supported operations and drain outstanding work before releasing buffers and sessions. Bound memory and retry counts. Preserve input on recoverable failure.

## Choose the boundary already present in the app

For embedded generation distinguish **graph execution**, **generation runtime** and **product SDK**. A graph alone lacks orchestration: verify exact token IDs, chat template, masks, positions, decoder state, stop tokens, context limits and cleanup. A direct test on cached weights cannot certify SDK registration or the installed app. Never invoke a CLI, start a service or query a potentially networked catalog merely to discover a cache. If ordinary startup may not provision, test a missing provider separately from missing weights under the intended account. Expect manual operation without acquisition in both cases. Require separately approved repair.

Use both exact-format and meaning checks. Ask for a case-sensitive identifier and summarize a note that rejects one option and leaves a date unconfirmed. Grade casing, negation, names, unresolved facts and leakage independently. Reject partial generations; never execute model-produced commands.

For a repair, follow the active feature flag through the packaged entry point, including any portable path. A smoke test with the flag off can stay green through a broken rollout. Add an adverse case that fails before the fix, or describe it precisely when tests are out of scope. Keep changes inside the requested boundary.

Follow the applicable row only. These are integration patterns, not a compatibility certification. Prefer a small adapter over changing UI frameworks, deploying a second service or requiring a new installer. For optional capabilities, prevent the unsupported branch from loading native libraries at startup.

| Project signals | Change and verification boundary |
|---|---|
| WinUI 3, WPF, WinForms, .NET | Inspect `TargetFramework`, package references, runtime identifiers, activation and manifests. Keep commands/view models or event handlers thin. Dispatch results to the owning UI thread only for the current request. Check clean installed launch, architecture and native payload separately from a debugger build. |
| Native C++ or C++/WinRT | Check CMake/MSBuild inputs, Windows SDK projections, binary architecture and [runtime distribution mode](https://learn.microsoft.com/windows/ai/new-windows-ml/distributing-your-app). Keep [session lifetime](https://onnxruntime.ai/docs/get-started/with-cpp.html) and input storage valid through completion. Use the existing resource-ownership pattern. Test startup without the optional DLL and shutdown with a request outstanding. |
| Tauri 2 | Inspect the Rust crate, [commands](https://v2.tauri.app/develop/calling-rust/) and [window capabilities](https://v2.tauri.app/security/capabilities/). Keep Windows dependencies target-specific. Pass an app-owned asset ID; validate access in Rust. Schedule blocking inference away from the event loop, stream progress and revoke access on navigation. Test cancellation, denied windows and non-Windows startup. |
| Flutter desktop | Keep the Dart service abstract. Check existing plugins before adding [a platform channel](https://docs.flutter.dev/platform-integration/platform-channels). Marshal callbacks on the platform thread, keep inference work off it and release native buffers after outstanding calls settle. Check [packaged Windows assets](https://docs.flutter.dev/platform-integration/windows/building), missing plugin behavior, repeated navigation and non-Windows tests. |
| Node.js or Python | Inspect the lockfile and native package support for the deployed interpreter. Keep blocking work away from request handlers; consider [Node workers](https://nodejs.org/api/worker_threads.html) or a bounded [Python executor](https://docs.python.org/3/library/asyncio-task.html) appropriate to the binding. Cancellation of a caller does not prove native work stopped. Test saturation and resource release under the service account. |

## Electron image understanding

Inspect `package.json`, the lockfile, build targets, renderer/preload boundary, existing image services and packaging exclusions. Find the consumer: alt text needs a description; searchable labels need classification; copying signs needs OCR. Ask one output question only if the consumer leaves this unclear.

For captions, first check the existing cross-platform provider. If none fits, compare a shared local vision-language model with a Windows-specific path. Consider [Image Description](https://learn.microsoft.com/windows/ai/apis/image-description) only after confirming eligible hardware, MSIX, capability declaration, region and the bridge in the actual build. For [Foundry Local vision](https://github.com/microsoft/foundry-local/tree/v2.5.0/samples/python/vision), verify image input in the selected **Node** binding and variant independently. A Python sample does not validate Electron. A shared [multimodal engine](https://github.com/ggml-org/llama.cpp/tree/master/tools/mtmd) may be simpler where every target needs the same behavior.

Keep privileged inference in an existing app service or [utility process](https://www.electronjs.org/docs/latest/api/utility-process). Expose a narrow request/cancel interface via the application's validated IPC boundary. Validate sender, file access, type and decoded dimensions; cap concurrent work. Avoid arbitrary renderer-controlled paths or shell commands. Load Windows-only dependencies conditionally. Verify [native modules](https://www.electronjs.org/docs/latest/tutorial/using-native-node-modules), assets and startup in the installed app. Preserve existing Mac/Linux behavior. Check a text-free scene, a different action, corrupt input and denied model acquisition. [Microsoft's Electron classification sample](https://learn.microsoft.com/windows/apps/dev-tools/winapp-cli/guides/electron-js-winml) cannot demonstrate captioning or NPU use.

For a JavaScript CPU experiment, the [image-to-text task list](https://github.com/huggingface/transformers.js/blob/main/.ai/skills/transformers-js/references/TASKS.md) and a [versioned ONNX caption model](https://huggingface.co/Xenova/vit-gpt2-image-captioning/tree/077550ae0729f9af280c9d885ea9b0380fc8e815) give a starting point. Check processor files, runtime support, provenance and rights first. Do not promise accuracy or packaged support. Compare two scenes with similar objects doing different things. With screen-reader users, check that the description is associated with the selected photo, announced once, editable or dismissible and never overwrites human alt text. Label generated suggestions and offer a correction path.

Bound retained handles and decoded pixels across windows, including cancelled work still draining. Keep optional native modules out of unconditional startup imports. Choose a qualified route before sending private input. If a worker stalls, enforce a deadline and wait for confirmed termination before reusing capacity. Never send the same input to a second backend after an ambiguous failure.

## Combine capabilities without merging their requirements

For a meeting assistant, qualify transcription, summarization and retrieval independently. Preserve a good transcript if summarization fails. Keep users’ histories separate. Validate tool permissions before effects. If only one large model fits, serialize stages and measure swap time. If live search cannot wait, reconsider the memory budget or choose a smaller model that still meets the quality floor.

For summaries check input limits and preserve names, amounts and negation. For transcription distinguish live and recorded contracts, locale, audio format and partial vs final results. For search, pin query/document encoders, normalization, chunking and metric. Equal vector dimensions do not prove compatibility. Rebuild a separate index if the vector space changes; enforce current authorization on results and rollback copies.

For OCR without desktop package identity, compare a permitted existing recognizer or a licensed [local engine with language data](https://github.com/tesseract-ocr/tesseract). Preserve manual entry when none qualifies. For segmentation, test the mask against labeled regions; for editing, preserve unaffected pixels and undo. A generated reconstruction cannot certify redaction.
