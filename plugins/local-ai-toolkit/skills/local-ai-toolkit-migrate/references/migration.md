# A reversible provider change

Decide per operation.

| Request | Decision |
|---|---|
| Optional, no demonstrated gain | Keep the permitted incumbent. |
| Approved experiment | Test within scope; leave defaults alone. |
| Mandated switch | Plan it even at parity. Require release gates and authority before rollout. |
| Unsafe restore | Block it. Never revive excluded routes or revoked access. |

## Capture a baseline that can actually be restored

For each operation, target group and operating mode, record the following from the deployed revision or mark it unknown. Use redacted identifiers, never production prompts or credentials.

| Record | Discriminating check |
| --- | --- |
| App revision, artifact, effective configuration, selected process, runtime and native libraries, model and companion asset digests, driver and device | Follow one request to the actual loaded artifacts. Does a clean installed launch select the same path as development? |
| Inputs, roles, units, limits, language, ordering, output schema, confidence or refusal, error categories, cancellation and completion | Replay synthetic boundary cases through the public feature. A successful transport response containing invalid fields is a failure. |
| Stateful dependencies, including conversation format, prompt template, adapters, index generation, cache keys and tool permissions | Can a session started before the switch finish safely? Can the previous build read new writes without loss? |
| Acquisition, update and deletion owner for each asset, licenses, identities, storage and network limits | Test first use separately from restart. A warm cache cannot qualify a disconnected clean install. |

Write contract tests against the incumbent before introducing the candidate. Separate required behavior from accidental quirks. If the incumbent already violates a requirement, record that failure instead of making it the new standard. Use the existing application boundary; expose optional capabilities such as vision, tools and streaming explicitly. Reject unsupported requests before dispatch. Don't force every backend into a broad new abstraction.

For a second backend, map **operation + platform + policy + capability** to one eligible implementation. Keep the existing default unless changing it is requested. Bind the chosen route, model, state generation and request ID together at admission; recheck permissions and readiness at use. Don't race providers. Bound queue depth, concurrent sessions and memory across both; measure the cost of unloading one model to load the other. If a separate worker is necessary, agree on its deployment first, restrict callers, validate messages and test worker loss and shutdown.

## Embeddings: switch a pair, not a pointer to a model

Keep the existing query encoder and index for a generation-only move. For an actual search migration, version the query/document encoder pair, tokenizer, prefixes, pooling, normalization, dimensions, metric, chunking, metadata filters and reranker. Equal dimensions don't imply compatible vectors.

Build a separate index from an authorized snapshot. Track a high-water mark and replay permitted updates, deletions and access changes until caught up. Verify document coverage, labeled recall at the chosen rank, ordering and negative access cases. Atomically publish a manifest pairing the new query pipeline with its matching index. Pin readers to one generation; a failed build must leave the old pair usable. Budget disk for both. If the old generation cannot be kept current, block rollback until it is safely rebuilt.

Apply revocations and deletion policy to active, backup and rollback copies and cached answers. Reauthorize before retrieval, generation and display. Withhold restricted results if offline access evidence is too old. Test a revoked document after switching back. Restoring an old index must never restore old permissions.

If relevance drops while disconnected, first check whether **either** generation can enforce current access. Even the newer one may be stale. If neither qualifies, suspend restricted search and preserve manual work. Otherwise pair the authorized generation with its exact query pipeline. After restart, test both a known permitted hit and a revoked document, including snippets and cached answers. Do not erase the working copy to free staging space for a coordinated rollout.

## Policy and interrupted operations

Replacing an embedding export, even from the same repository, requires compatibility evidence for stored vectors. Fit a separate candidate index and measure cross-version drift, winner margins and held-out relevance. Pin each request to a complete artifact set, including unpacked sidecars. Keep the verified prior set and its current access rules until rollback has passed. A smaller download alone does not justify the switch.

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

Record old, candidate and restored results per target: artifact and asset revisions, build, installed launch, real output, placement, performance, cancellation, failed provisioning, policy checks and remaining unknowns. Before any separately authorized rollout, assign a release owner, stop conditions and rollback owner. For a failed gate, halt new admissions, drain or cancel in-flight work safely, reconcile effects, restore the compatible artifact, configuration and data generation, then repeat installed smoke and policy checks. If neither route is safe, disable only the affected feature. Retire the old path only after the agreed observation window, proven rollback, coverage, rights and explicit approval.

For disconnected deployments, show headroom per volume with the incumbent retained. Include staging, unpacking, scratch and any additional rollback copies at peak. Example: 520 MB needed against 500 MB free is 20 MB short. Hold rollout. Verify unpacked digests against trusted pins. Simulate interrupted activation in an approved disposable environment and prove recovery. Test disconnected first launch, restart and the full offline interval. Compare paired cases: one newly wrong quantity can trigger rollback even when total errors tie.

**Scope check:** “Show whether this classifier uses the GPU” needs placement evidence, not this migration. “Sort image filenames” needs neither inference nor provider changes.

## Primary sources checked 2026-12-21

- [Ollama Modelfile reference](https://github.com/ollama/ollama/blob/main/docs/modelfile.mdx) — moving upstream reference for template and parameter semantics; compare with the deployed release.
- [Foundry Local SDK migration](https://learn.microsoft.com/azure/foundry-local/reference/reference-sdk-migration) — C# 0.8.0 transition, manager, catalog and variant selection; not a guarantee for other bindings or models.
- [Standalone ORT to Windows ML](https://learn.microsoft.com/windows/ai/new-windows-ml/migrate-to-windows-ml) — modern Windows ML runtime distribution and migration choices.
- [Windows ML logs](https://learn.microsoft.com/windows/ai/new-windows-ml/logs) — session evidence and version-specific limits of device counts.

Before edits and release, record the applicable version, channel, source and date. Recheck changed bindings, model terms, platform support and native dependencies. If current documentation is unavailable, use matching pinned material or mark the affected step unverified. These sources describe mechanisms, not results for the target app.
