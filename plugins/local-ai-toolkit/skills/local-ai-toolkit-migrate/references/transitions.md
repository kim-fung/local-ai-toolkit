# Two worked transitions

Source check: 2026-12-21. These are proposed comparisons, not benchmark results. Verify every SDK contract against the target release. No acquisition, system change or rollout is authorized by an example.

## Ollama to Foundry Local for Windows summaries

**Goal:** remove a separately managed service while keeping macOS and search working. If Windows embeddings still require Ollama, report the narrower benefit and weigh the cost of maintaining two backends.

1. Freeze the [effective Modelfile](https://github.com/ollama/ollama/blob/main/docs/modelfile.mdx): artifact, adapter, template, system instructions, stops, overrides, tokenizer, roles, context, tool schema, truncation and sampling. Compare rendered boundaries and token counts on synthetic conversations. Watch for doubled wrapping, early stops and missing final turns. For llama.cpp preserve the actual GGUF and custom template. If exact assets are mandatory, retain the incumbent unless their use is demonstrably supported and licensed.
2. Trace the installed server and final inference destination. For a [Foundry Local 2.5.0 C#](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/README.md) candidate, qualify native architecture, in-process mode, lifecycle and the exact variant ID, revision, precision, provider and processor per target. A URL change does not establish parity. Test streaming, tools and cancellation with that binding. Never copy a sample's provider downloads into offline startup. Do not pass an empty provider list to acquire none; skip the acquisition call.
3. Put only Windows generation behind an opt-in switch. Keep existing search and Mac defaults. Preserve structured messages, revalidate permissions and start a fresh session if caches are not portable. Never silently convert weights or discard history.
4. Check sizes, rights, storage and integrity of runtime, providers, catalog metadata, tokenizer and model before activation. Exercise denied and interrupted setup, missing assets, corruption and disconnected restart under the installed user. For an offline first launch require verified preprovisioning. Do not delete a shared cache.
5. Compare held-out names, negations, decisions, changed dates, final action items, refusals and schemas. Test empty and maximum context, cancellation after partial text, interruption after a possible tool effect and a clean restart on the old route. A fast but incorrect summary fails.

## Standalone ONNX Runtime to Windows ML

**Goal:** reduce Windows provider servicing for a cross-platform classifier. Compare a tuned incumbent first. A slow decoder or transfer bottleneck can survive an engine switch.

1. Pin the graph, external data, operator set, custom operators, labels, resize, crop, channels, normalization, input names, types, layout, dynamic ranges and output decoding. Compare approved tensors against independent CPU results, raw tolerance and decoded labels near thresholds. Repeat with actual images, malformed input and shape extremes.
2. Check [the Windows ML runtime mapping](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions) and [migration procedure](https://learn.microsoft.com/windows/ai/new-windows-ml/migrate-to-windows-ml) against the exact binding, operators, provider, driver, identity, servicing, rights and offline acquisition. Shared updates may violate a fixed binary requirement. Experimental Task APIs are not a production replacement.
3. Build a Windows-specific artifact. Avoid accidental dual native ORT copies. Preserve the prior build; allow an in-process toggle only after proving coexistence and actual native library selection. Keep other platforms' packages and startup paths independent. Test each installed artifact without relying on the other OS's assets.
4. Compare incumbent, CPU and candidate on the same inputs and hardware. Match the installed request to actual assignments and operator traces. In [Windows ML logs](https://learn.microsoft.com/windows/ai/new-windows-ml/logs), `EP Device Usage` requires ORT 1.27+. Provider-wide node totals can repeat across devices. Count them once; they cannot establish per-device placement. Report preprocessing separately and require additional vendor evidence for ambiguous fused execution.
5. In a permitted fault test, lose the accelerator. Optional placement may use a qualified local path within the deadline. Mandatory placement must fail closed. Restore the prior build and retest disconnected. Check which runtime actually loaded; a changed shared library can invalidate rollback.
