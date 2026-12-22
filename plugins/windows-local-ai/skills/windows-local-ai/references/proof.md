# Verification and recovery

Evidence guidance checked 2026-12-21. Recheck the runtime, device and model version for each claim.

Use supplied evidence first. Obtain scoped permission before live workloads, device inspection, trace capture, network or hardware changes. A test description is not permission. If blocked, provide the exact unexecuted test, prerequisite and evidence expected. For a switch assessment establish a measurable gap first; preserve the incumbent and do not edit unless asked.

## Separate observed facts from claims

Use the project's documented build and test commands. Record command, exit, revision, package, target architecture, OS build, SDK/model revision, data boundary and evidence location. Keep personal identifiers, private paths, model inputs and raw customer output out of reports. Record passed, failed, blocked or skipped with reasons. A timeout is a failure. Missing access is blocked. A simulated fault proves only the exercised control flow.

| Question | Evidence | Insufficient alone |
|---|---|---|
| Can the app ship? | Reproducible locked build, correct installed identity, launch, runtime assets and rights on the target | Editor run, package generation |
| Does it work? | Installed app processes two distinct held-out inputs and a negative case; verify the output contract | Successful call, loaded model, listening server |
| Is inference local? | Trace capture through service, model, tools, logs and output. Observe outbound behavior on synthetic data and repeat with external networking denied under permission. | Loopback URL, cached weights, airplane mode alone |
| Which device ran it? | Correlate the exact model and request with graph assignment, runtime traces and vendor evidence where necessary | Inventory, requested device, provider list, busy graph in Task Manager |
| Is it faster? | Same inputs, quality and device. Compare end-to-end results with incumbent and CPU where feasible. | Enabling a provider or one warm run |

**Manual inventory:** With consent use Settings → System → About, Task Manager and Device Manager for OS, architecture, RAM, adapters and driver versions. Inspect runtime dependencies, app identity, OS API presence, language/model readiness and registered providers inside the target process. Compare the installed payload to the lockfile. On remote or virtual systems label guest observations explicitly. Without access, specify the missing check and avoid assumed fallback or timing claims.

For [ONNX Runtime profiling](https://onnxruntime.ai/docs/performance/tune-performance/profiling-tools.html), distinguish CPU preprocessing from graph execution. [Windows ML logs](https://learn.microsoft.com/windows/ai/new-windows-ml/logs) may repeat provider-wide counts on several devices. Do not add them together. Report mixed or unknown placement when appropriate. Strict all-node placement needs evidence for fused partitions and supported shape ranges.

Measure cold initialization and warm runs separately. Report sample count, latency distribution, peak memory, workload, quality, failure rate and power settings. Include queues, copies, preprocessing and model swaps. For text, separate time to first token from sustained throughput. Do not claim tail guarantees from small samples. Retest slowest required tier and deadlines with the accelerator disabled.

## Test the failure path

Deliver a per-architecture manifest: pinned source/export, unpacked paths, sizes, trusted digests, dependencies, rights, owner and repair steps. Under the intended account verify installed assets, disconnected first launch, cached restart, interrupted update and rollback. Reject missing sidecars. On success, timeout, error and cancellation verify descendants exit and scratch files are removed. Redact residual paths.

For an approved pretrained trial, freeze inputs, preprocessing and expected outputs before opening the model. Test a known positive, a confusable alternative and an out-of-domain negative. A closed-set classifier ranks a class even on nonsense; report false positives. For retrieval, compare a lexical baseline, independently checked tokens, normalized vectors and rankings on paraphrases. Check access before scoring and after rollback. Report model error separately from artifact, numerical and integration failures. A shared top result does not imply interchangeable vectors.

Trace a defect to the first diverging step. Compare one known input at the application boundary, immediately before inference, at raw output and after decoding. Use independently derived expectations. For images use an asymmetric fixture that exposes channel, stride and layout errors. Check the input buffer remains valid for the incumbent. For a classifier verify revision, output name, number and order of labels, finite values, score semantics and the business threshold. Test the representable values on either side of the threshold. Never treat a missing prediction as a negative prediction.

Count calls as well as outputs. A successful answer can conceal a prohibited attempt. With test doubles, assert zero remote calls under local-only policy, zero downloads on normal startup and zero CPU retries if acceleration is mandatory. Withhold claims about real egress or device placement until independently observed.

- Unavailable API, missing language, unsupported hardware or identity: distinguish each cause and preserve input. Recheck readiness; use at most one previously qualified equivalent local alternative if allowed. Required NPU means no CPU substitute. Otherwise offer an actionable unavailable state and leave the rest of the app usable.
- Missing or corrupt assets: reject unsafe revisions, use a permitted known-good copy or offer explicit repair. Never loop downloads. Test disconnected first launch, offline restart, the full required disconnected interval, interrupted provisioning and eviction independently.
- Memory or initialization failure: release idle resources, bound concurrency and retry only within policy. Never silently truncate required content or switch to a lower quality tier. Verify recovery after repair.
- Cancellation, invalid input, empty valid output or policy denial: do not retry through another provider. Check rapid selection changes, UI focus, repeated requests and late responses. Do not overwrite previous clipboard content automatically.
- Sensitive results: check clipboard history, cross-device sync, exports and synced folders before enabling copy. For a strict local boundary, require effective [history and sync exclusions](https://learn.microsoft.com/windows/win32/dataxchg/clipboard-formats#cloud-clipboard-and-clipboard-history-formats) or keep the text in-app and explain why. Test with synthetic data only.
- Migration: test old, new and rollback paths behind a reversible boundary. Compare rendered prompts, tokenization, errors, ordering, tools and cancellation on each platform. If output was shown or a tool could have acted, mark incomplete and reconcile effects before an authorized restart. Never silently replay a partial stream.
- Hybrid use requires explicit policy and consent before constructing remote requests. Check destination, region, cost, permissions, history, retrieved text, attachments and logs every turn. Unknown or mixed content stays restricted. Declining a download grants no permission to upload.

## Restore a working path without a migration specialist

Specify a rollback threshold before rollout. Example: one newly wrong quantity on the paired acceptance set triggers rollback even if total errors stay flat. Report regressions separately from fixes.

Before changing a provider, capture the old configuration, runtime, model, tokenizer, processor and compatible state as one known-good revision. Keep it available through rollout. Never overwrite the only working index. Pin each reader to a matching encoder and index generation. Replay authorized updates, deletions and revocations before switching back. If compatibility, current rights or access checks fail, keep the feature unavailable.

Stop new work, drain or cancel in-flight requests and fence late responses. Reconcile any possible tool effects against durable records. Restore the compatible revision and route together, without restoring old permissions. Run the installed build against a synthetic known answer, a denied request and an offline restart. Record any unresolved effects and the exact condition for trying the candidate again.

## Choose an oracle outside the implementation

Freeze a supported question and a near miss: “proposed Friday” cannot answer “Which date was approved?” Require no answer and no fabricated citation. Change only “proposed” to “approved”; require Friday with the matching passage. Score false answers and missed positives separately. Empty, truncated or failed generation is not abstention.

At display, match request ID, account and index revision against live state. Reject cancelled or incomplete replies. Require the cited ID in both authorized snapshots (own keys only), unchanged passage and exact quote. Then check meaning: “approved” occurs in “not approved”. Reject omissions, unsupported numbers and conflicting sources. Show no answer when unsupported. Test revocation and topic changes mid-request; check caches, snippets and history for leaks. Log only authorized evidence.

For search, reserve queries with **no relevant answer**. Report ranking before filtering, then correct accepted hits, declined positives and false accepts separately. Choose any cutoff on independent calibration data. A top-ranked result is not evidence that the corpus answers the question. Test incremental builds against a full rebuild, including duplicates and revocations. Reuse stored embeddings only under a matching encoder contract and current access.

Report compilation, model load, correctness and device execution separately. Source cannot prove behavior. On target changes recheck deployment gates, including OS support, and withdraw incompatible setup advice.

Keep evaluation inputs outside fitting. Check raw predictions against independent answers including a difficult boundary. Record provenance, split, transform, classes and revision. Synthetic fixtures show wiring and reproducibility; quality needs representative data. Time training, session creation, first prediction and steady state separately.

For OCR compare exact held-out words, decimals, dates and geometry where needed; a blank must stay blank. For descriptions check subjects and actions with a blind human and flag inventions. For summaries check factual retention and cross-request leakage. For retrieval use labeled ranking and access-revocation tests. For speech measure error by language and latency. For custom graphs compare independent reference tensors and tolerances. Never infer human acceptance from an automated check.
