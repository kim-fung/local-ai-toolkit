# A reversible provider change

The examples below are proposed comparisons, not benchmark results. Start with the operation the user wants changed. A chat migration need not touch search, and an execution-provider change need not change a model.

## Capture a baseline that can actually be restored

For each operation, target group and operating mode, record the following from the deployed revision or mark it unknown. Use redacted identifiers, never production prompts or credentials.

| Record | Discriminating check |
| --- | --- |
| App revision, artifact, effective configuration, selected process, runtime and native libraries, model and companion asset digests, driver and device | Follow one request to the actual loaded artifacts. Does a clean installed launch select the same path as development? |
| Inputs, roles, units, limits, language, ordering, output schema, confidence or refusal, error categories, cancellation and completion | Replay synthetic boundary cases through the public feature. A successful transport response containing invalid fields is a failure. |
| Stateful dependencies, including conversation format, prompt template, adapters, index generation, cache keys and tool permissions | Can a session started before the switch finish safely? Can the previous build read new writes without loss? |

Write contract tests against the incumbent before introducing the candidate. Separate required behavior from accidental quirks. If the incumbent already violates a requirement, record that failure instead of making it the new standard. Use the existing application boundary; expose optional capabilities such as vision, tools and streaming explicitly. Reject unsupported requests before dispatch. Don't force every backend into a broad new abstraction.

For a second backend, map **operation + platform + policy + capability** to one eligible implementation. Keep the existing default unless changing it is requested. Bind the chosen route, model, state generation and request ID together at admission; recheck permissions and readiness at use. Don't race providers. Bound queue depth, concurrent sessions and memory across both; measure the cost of unloading one model to load the other. If a separate worker is necessary, agree on its deployment first, restrict callers, validate messages and test worker loss and shutdown.

## Worked transition: Ollama summaries to Foundry Local on Windows

**Request:** “Let our Windows notes app summarize without requiring a separately managed Ollama service. Keep Mac and search working.” The potential gain is removing a service prerequisite, not better prose. Compare against keeping the managed service. If a deployment still requires users to manage a server, it hasn't solved this problem.

1. **Identify the real prompt.** For a Modelfile-based incumbent, capture the effective `FROM` artifact, `TEMPLATE`, `SYSTEM`, adapter, stop sequences and parameter overrides, not just the model tag. Pin tokenizer and special tokens, role separators, tool schema, context and output budgets, sampling and truncation policy. With synthetic multi-turn input, compare rendered boundaries and token counts where observable. Check for a doubled system message, duplicated chat wrapping, early stop or missing final turn. Never feed a preformatted prompt through a second template by accident.
2. **Qualify one binding.** For a C# Windows target, the Foundry Local SDK migration documentation distinguishes the older REST-oriented design from the manager/catalog model in 0.8.0 and later. Verify the exact supported release, in-process execution versus web service, native architecture, packaging and lifecycle. Don't translate a legacy endpoint recipe by swapping the URL. Resolve the catalog alias to the actual selected variant, revision, precision, processor and provider on each device. Verify the required context, language, streaming, cancellation and tool support with that combination. Selection, download, load and successful inference are different events.
3. **Change one path.** Put the Windows summary adapter behind an opt-in setting. Keep Ollama for other supported operations and Mac; confirm whether Windows search still needs the service. If so, report the narrower gain and reconsider the cost of two backends. Preserve structured messages as the source of history. Start a fresh session when caches or token state aren't portable. Don't silently convert pinned weights or discard history.
4. **Test delivery.** Map each runtime, execution provider, catalog record, model and tokenizer to an approved source and storage location. Check size, free space, terms and integrity before activation. With permission, exercise denial, interrupted acquisition, corrupt cache, clean launch and restart disconnected under the installed user. Check for hidden catalog refresh or repair attempts. Isolate invalid assets; offer an approved repair or a known-good allowed local route, not a retry loop. If first launch must work offline, prove licensed preprovisioning on a clean image or block that target.
5. **Test meaning.** Use unseen synthetic notes with similar names, a negated decision, a revised date and a long final action item. Compare fact preservation, omissions, inventions, refusal and structured fields against a reviewed rubric, not byte-identical prose. Test empty input, the context boundary, cancellation after one paragraph and an interrupted tool result. A lost negation blocks rollout even if the new route is faster. Restore the previous setting and repeat the same tests after restart.

**Change one constraint:** If the exact existing artifact and template are mandatory and the catalog path cannot demonstrate both, retain Ollama. Reopen only with a supported, licensable way to bind and verify those exact assets. Same family name or similar output cannot satisfy an identity requirement.

## Worked transition: standalone ONNX Runtime to Windows ML

**Request:** “Reduce Windows provider servicing work for our cross-platform image classifier.” Compare a Windows ML build with the current standalone ONNX Runtime (ORT) build and a tuned incumbent. If the actual complaint is slow inference, first locate time in decoding, copies, queuing and graph execution. Changing distribution won't cure a slow image decoder.

1. Freeze graph and external data, opset, custom operators, label order, resize and crop, color channels, normalization, tensor names, layout, type, dynamic shape bounds and output decoding. Save approved test tensors and trusted CPU results. Compare raw scores within agreed absolute and relative tolerances **and** decoded labels, especially near a decision threshold. Repeat end-to-end from image files to catch preprocessing differences; include malformed input and shape extremes.
2. Check the target Windows ML release's ORT mapping, binding, supported operators, execution provider prerequisites, driver, architecture, identity, servicing and offline acquisition. Compare framework-dependent updates with the team's reproducibility policy. A requirement for identical runtime binaries on every platform can favor retaining standalone ORT. Do not treat experimental task APIs as a production replacement for stable graph execution.
3. For a full Windows switch, build a separate Windows artifact using the documented Windows ML runtime path instead of accidentally bundling two competing native ORT copies. Preserve the old artifact for rollback. If both implementations must remain selectable, verify supported coexistence and actual library resolution; otherwise select between builds, not a pretend in-process toggle. Keep Mac dependencies, imports, startup registration, packaging and signing independent. Inspect both published file lists and test installed launch and classification on each platform without the other platform's runtime. A Windows build cannot prove Mac operation.
4. Compare CPU, incumbent provider and candidate on the same images and devices. Correlate the actual app session with provider registration, assignments, execution traces and fallback. In Windows ML logs with ORT 1.27 or later, `Assigned Nodes` can repeat a provider-wide total for multiple devices. Count it once; don't infer a device split. For fused work require appropriate provider evidence. Report host preprocessing separately. Registration, requested device and utilization alone cannot prove graph placement.
5. Simulate loss of the preferred accelerator in an authorized test. If optional, try one healthy qualified local alternative within the deadline; if required, report unavailable. Partial CPU execution fails an all-NPU requirement. Restore the prior artifact and exercise the same inputs, including offline restart. Requalify affected shapes and providers after driver or runtime servicing. If the prior binary now loads a different shared runtime, rollback is not yet proven.

## Embeddings: switch a pair, not a pointer to a model

Keep the existing query encoder and index for a generation-only move. For an actual search migration, version the query/document encoder pair, tokenizer, prefixes, pooling, normalization, dimensions, metric, chunking, metadata filters and reranker. Equal dimensions don't imply compatible vectors.

Build a separate index from an authorized snapshot. Track a high-water mark and replay permitted updates, deletions and access changes until caught up. Verify document coverage, labeled recall at the chosen rank, ordering and negative access cases. Atomically publish a manifest pairing the new query pipeline with its matching index. Pin readers to one generation; a failed build must leave the old pair usable. Budget disk for both. If the old generation cannot be kept current, block rollback until it is safely rebuilt.

Apply revocations and deletion policy to active, backup and rollback copies and cached answers. Reauthorize before retrieval, generation and display. Withhold restricted results if offline access evidence is too old. Test a revoked document after switching back. Restoring an old index must never restore old permissions.

## Policy and interrupted operations

Define the allowed device boundary, including redirected inputs, remote sessions, extensions and output sinks. Trace the actual destination behind a local client. Separate model acquisition, inference, tools, telemetry, crash reports, clipboard sync and updates. With authorized synthetic checks, observe attempts while connected as well as operation disconnected. A firewall denial is not proof the app never tried.

Cloud is a separate explicit choice, not the last retry. Before constructing any remote request, require policy and current consent covering user, data class, history, attachments, retrieved text, embeddings, tool results, destination, region, retention, cost and connectivity. Treat unknown or mixed content as restricted. Show the destination, honor revocation before dispatch and stop further sends on withdrawal. Never imply that data already sent was recalled. Declining a model download grants no cloud permission.

| Failure point | Required behavior and test |
| --- | --- |
| Transient failure before output, with no possible side effect | Stop the old attempt, discard late callbacks by attempt ID and permit at most one approved equivalent local recovery within the original deadline. No qualified route means unavailable. |
| Cancellation, invalid input, policy denial or safety refusal | Stop, release resources and preserve the reason. Assert no further dispatch, including automatic SDK retries. |
| First visible delta, then connection loss | Mark the draft incomplete, never append another provider's continuation or commit partial structured data. Allow only an explicit fresh attempt after reconciling effects. Assert one terminal state and no late text. |
| Tool arguments arrive in fragments | Buffer by call, validate complete arguments and authority before dispatch. Never execute a fragment. Use inert tools in comparisons. |
| Tool may have acted, even with no visible tokens | Record a durable operation key before dispatch. On timeout or crash, reconcile against the tool's authoritative status. A missing acknowledgement is not a failed action. Don't replay on rollback or regenerate a fresh key to retry. If unresolved, stop for review. |

For example, let a test calendar record a create operation, then drop its reply. Restart on the old provider. Verify one calendar entry, no second dispatch and a reconciled result or explicit unresolved status. A provider-generated call ID alone need not survive regeneration. A rollback changes future routing; it does not undo a calendar entry.

## Release decision

Agree on quality floors and tolerances before timing. Freeze workload, output budget, decoding, hardware, power state, concurrency and cache state. Alternate runs, distinguish cold acquisition, load and first result from warm end-to-end latency, and include copies, queuing and switching. Report sample counts, failures, first-token delay, throughput with tokenization differences noted, median and tail latency where supported, peak memory and disk. Repeat quality checks after quantization or model changes. Don't infer a percentile guarantee from a small sample or average away an unsupported fleet group.

**Scope check:** “Show whether this classifier uses the GPU” needs placement evidence, not this migration. “Sort image filenames” needs neither inference nor provider changes.

## Primary sources checked 2026-12-21

- [Ollama Modelfile reference](https://github.com/ollama/ollama/blob/main/docs/modelfile.mdx) — moving upstream reference for template and parameter semantics; compare with the deployed release.
- [Foundry Local SDK migration](https://learn.microsoft.com/azure/foundry-local/reference/reference-sdk-migration) — C# 0.8.0 transition, manager, catalog and variant selection; not a guarantee for other bindings or models.
- [Standalone ORT to Windows ML](https://learn.microsoft.com/windows/ai/new-windows-ml/migrate-to-windows-ml) — modern Windows ML runtime distribution and migration choices.
- [Windows ML logs](https://learn.microsoft.com/windows/ai/new-windows-ml/logs) — session evidence and version-specific limits of device counts.

Before edits and release, record the applicable version, channel, source and date. Recheck changed bindings, model terms, platform support and native dependencies. If current documentation is unavailable, use matching pinned material or mark the affected step unverified. These sources describe mechanisms, not results for the target app.
