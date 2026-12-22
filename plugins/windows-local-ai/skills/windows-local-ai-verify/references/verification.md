# Verification worksheet

Use only approved evidence. A missing diagnostic is an unknown, not a reason to acquire tools. Keep individual traces local, redact paths and identifiers, and retain only agreed results.

## Follow one request

1. **Match the artifact.** Record target class, installed build, process and helper boundaries, active configuration, runtime/provider versions, model revision, preprocessing, precision, shapes and cache state. Compare packaged assets with those actually loaded. Separate capability, availability, readiness and a completed call. If logs disagree, match the same launch, session and request by time and a temporary nonpersonal label; don't combine evidence across versions.
2. **Check meaning.** Define pass criteria before timing. For classification, compare decoded labels and scores to trusted outputs within task-specific tolerance; check resizing, channel order, normalization and label mapping. For OCR, score held-out fields including punctuation and blank pages. For summaries, review facts and omissions on unseen synthetic notes, not just fluency. Include difficult cases, repeats, malformed input and cancellation. Count attempts, acceptable outputs, failures, timeouts and cancellations separately. Repeat after quantization or fallback. A fast wrong answer fails.
3. **Locate execution.** For each relevant shape, line up the requested policy, available providers, selected device, graph assignment and executed operator or partition events with the completed call. Separate host decode, copies, synchronization and postprocessing. Distinguish a graph split from abandoning a session and retrying elsewhere. If a trace shows NPU convolution and CPU graph resize, report mixed, not all-NPU. That may meet a convolution-only requirement but fails full placement. If only the provider is visible, device attribution remains open. Never infer internal placement of fused operations, or compute time shares from node counts.
4. **Challenge locality.** In an approved sandbox compare empty start, provisioned start and cached restart with external networking denied. Separately review authorized connected observations for attempted traffic, destinations and deferred uploads after reconnect. Include service processes, remote sessions, redirected capture, catalog requests and synced exports. Offline success alone cannot exclude attempted egress. Without suitable observations leave the privacy claim open.
5. **Check recovery.** Use prearranged fixtures, never damage a working cache. Check missing or incompatible assets, memory pressure and unavailable devices. Expect an actionable error, no retry loop, and at most one approved readiness recheck for transient loss. Only previously qualified, policy-compatible local fallback counts; measure its slowest target. Verify no silent truncation, no retries after cancellation and no repeated tool effects. Mark partial output incomplete. Retest a fresh request after authorized restoration of the known-good revision and current permissions.

## Isolate the failure before tuning

- **Development only:** check installed flags, native payload, unpacked sidecars, account permissions and readiness. Identify the connecting process and stage on first launch.
- **Second request hangs:** trace admission, open, inference and release. After timeout check descendants, scratch files and reserved slots. Don't kill processes or clear caches.
- **Plausible but wrong:** compare template, tokens, cutoff, stop reason and displayed text. Pair scenes differing in action; count invented objects separately.

## Grounded answers

Freeze paired questions and passages. A proposed date is not an approved date: require explicit no-answer, not a guess or an unrelated citation. Change the passage to confirm approval; require the correct date and exact authorized revision and span. Revoke access and repeat, including cached history. Check retrieval, evidence sufficiency and final output separately. Count unsupported answers and missed positives; don't credit timeouts or incomplete generations as abstentions. Report new critical errors even if totals tie.

Compare the full authorized line with the clipped preview. Check chunking, transforms, cutoff and evidence reaching generation. Report conflicting revisions with provenance.

## Worked example: a Windows ML classifier

In the installed session's `WinmlRundown.log` (ORT 1.27+), inspect `EP Device Usage`. Provider A showing 38 assigned nodes beside both GPU and NPU means **38 assigned to A**, not 76. Device shares, including CPU within a mixed provider, remain unknown. Flag missing sections.

Match request, partitions, model revision and shape. CPU decode outside the graph permits all-NPU inference; CPU graph resize plus NPU convolution proves mixed execution. An opaque partition blocks whole-graph claims. Never fill gaps with repeats or other sessions.

If evidence is missing, offer the linked Microsoft capture procedure to an authorized operator. WPR tracing requires administrator access. Never elevate or install as part of diagnosis. The rundown script may try to install a missing exporter; defer it until the tools are provisioned separately. Agree on the profile, capture window and retention first. Have the operator start the approved capture before app launch, reproduce one synthetic request, stop only that capture even on failure, and process the trace locally. Keep a redacted finding and follow the agreed cleanup policy for trace and export files. Without capture access, inspect available app logs manually and list the missing observation.

## Time equivalent work

For missing passages check ranking, chunk boundaries, model pairing and access. Otherwise compare prompt, output and resolved citations against that revision. Recheck after access changes and in a fresh conversation. A fallback quote cannot verify free-form generation.

Before attributing a difference to quantization, pair the exact original and export revisions, tokenizer and evaluation corpus. Compare corresponding-vector cosine, query-to-document similarity drift, score margins and ranking changes against predeclared tolerances. Evaluate access controls on both indexes. Don't use elapsed time alone to pick an export. Separate session construction from first request and warm reuse, and disclose which preprocessing and allocation costs were included. A process peak includes the runtime, host and buffers.

Separate fitting, export and startup. Check class order, metadata, input types and shapes. Test held-out challenges against independent labels and a numeric reference: engines can agree on wrong predictions. Report failures and silent path changes alongside timings.

Freeze app, device, power and thermal conditions, input mix, shape, batch, concurrency, token limits, decoding, quality floor and timing boundaries. Interleave independent repetitions across routes to reduce drift. Change only the variable under test; otherwise describe whole configurations, not causal gains. Split fallback from intended runs. Repeat without profiling overhead. Keep peak memory, errors and all attempt counts next to success-only timings. Don't rank routes with unequal quality or missing coverage.

Use a monotonic clock. Cold means first request from a fresh process with provisioned assets, including startup and model load; record acquisition separately. Warm means a reused ready session after a fixed warm-up. Include queuing, conversion, transfers and final output in both. For streaming separately record time to first visible token and, if measured, output tokens after the first divided by seconds from first to last token for the same tokenizer. Never infer token rates from request counts. Compare tail latency to the agreed budget; repeat across sessions and report variation. Tiny samples describe observations, not guarantees.

## Optional offline arithmetic

PowerShell 7, from the skill directory, only with permission for the script and the specific file:

```powershell
pwsh -NoProfile -File ./scripts/measure-samples.ps1 -Path 'C:\bench\samples.json'
```

Supply a small trusted UTF-8 JSON file on local storage by absolute literal path. No network drives, links, synced files or special devices. The script does not inspect storage topology, run inference, execute supplied content or write files. An unreadable file or invalid sample stops the calculation. Check path, encoding and schema locally; never upload the file for repair.

Use a nonempty array of successful completed requests with exactly these fields once per object:

- `cohort` and `route`: anonymous string labels, each starting with a lowercase ASCII letter followed by up to 31 lowercase ASCII letters, digits or hyphens. One cohort per file identifies one matched workload and target. Each route identifies one configuration, not a verified device. Keep the mapping separately. The calculator checks labels, not experimental truth.
- `phase`: `cold` or `warm`. `ms`: finite positive JSON number in milliseconds, representable as a double. No strings, missing values or special numbers.
- `serial`: same JSON boolean throughout. Use `true` only for complete back-to-back single-request sequences per group without overlap, idle gaps, batching or omitted failures. Otherwise use `false`. For concurrent work measure completions over an independently observed wall-clock window instead.

Synthetic arithmetic example:

```json
[
  {"cohort":"set1","route":"a","phase":"cold","ms":900,"serial":true},
  {"cohort":"set1","route":"a","phase":"warm","ms":100,"serial":true},
  {"cohort":"set1","route":"a","phase":"warm","ms":300,"serial":true}
]
```

**Manual alternative and output:** Validate the same conditions. Within each `cohort`, `route` and `phase`, sort milliseconds ascending. Report `countSamples`, `minMs`, `medianMs` (average the middle pair for even counts), `p95Ms` (one-based rank ceiling of 0.95 times count) and `maxMs`. For at least two serial warm samples, `requestsPerSecond` is 1000 times count divided by total milliseconds, not the mean of individual rates. Otherwise or for arithmetic overflow report unknown (null). Example warm median 200 ms, p95 300 ms, 5 requests/s; cold 900 ms, rate unknown. Missing groups are unmeasured, not zero.

## Optional primary sources

Reviewed 2026-12-21. For Windows ML with ONNX Runtime 1.27 or later, [Windows ML rundown logs](https://learn.microsoft.com/windows/ai/new-windows-ml/logs) describe provider-wide assigned counts repeated across devices; do not sum them. Interpret existing approved evidence only. For the PowerShell 7 helper, [.NET JSON document parsing](https://learn.microsoft.com/dotnet/standard/serialization/system-text-json/use-dom) describes the read-only document model. Recheck version-sensitive details when the deployed runtime changes; no live lookup is needed for this worksheet.
