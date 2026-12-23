# Performance lab (0.5 preview)

**Experiment.** See [all examples](../README.md).

Compare two serial streaming routes from a completed, authorized experiment. PowerShell 7 only. The lab reads measurements offline. It never launches a model, inspects a device, or establishes which processor executed the work.

## Try the synthetic example

From the repository root:

```powershell
pwsh -NoProfile -File examples/performance-lab/compare.ps1
pwsh -NoProfile -NonInteractive -File examples/performance-lab/test.ps1
```

**Synthetic only.** `fixture.ps1` invents five note lengths with four repeats, alternating route order and a delayed first token. The fictional candidate finishes warm requests sooner at p95 (1,830 vs 2,745 ms), yet its first token arrives later at p95 (245 vs 215 ms) and its peak is higher (2,900 vs 2,550 MiB). These numbers illustrate a trade-off. They say nothing about a product or device. `test.ps1` mutates those records to exercise missing pairs, failures, fallback, quality loss and invalid data.

Inspect the input shape without writing a file:

```powershell
& ./examples/performance-lab/fixture.ps1 | Select-Object -First 1 | ConvertTo-Json
```

## Prepare matched observations

Use the [verification worksheet](../../plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/references/verification.md) to agree on the experiment first. Keep the protocol and expected trial list separately. Use only approved, redacted evidence. With permission for the input and local temporary storage:

```powershell
pwsh -NoProfile -File examples/performance-lab/compare.ps1 -Path 'C:\bench\matched.json'
```

Use a small trusted UTF-8 JSON array on local storage by absolute path. Keep the input and temporary directory off shares, links and synced storage. The lab writes a random temporary JSON file containing cohort, route/metric, phase, duration and serial flag for the repository's [measure-samples helper](../../plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/scripts/measure-samples.ps1), then deletes it in `finally`. A forced stop may leave `lab-*.json` behind. No prompts, outputs, personal IDs or paths belong in the data.

Each row represents one attempt. All 16 fields are required. Strings start with a lowercase ASCII letter and contain up to 32 lowercase letters, digits or hyphens. Use JSON numbers and booleans directly.

| Fields | Contract |
| --- | --- |
| `source` | `synthetic` or `observed` throughout. Never relabel the fixture. |
| `cohort` | One protocol ID covering target, app build, runtime, model revision, tokenizer, power, thermal state, cache preparation, measurement boundaries and memory scope. Record the sole intended route difference separately. |
| `workload`, `rubric` | Fixed IDs for the held-out inputs, preprocessing, batch one, decoding settings, token budget and the agreed acceptance test. Review facts, omissions and truncation before accepting each answer. |
| `trial`, `route`, `phase` | Use one ID per input and repetition. Include it exactly once for each combination of `baseline`/`candidate` and `cold`/`warm`. Interleave routes and repeat across sessions. |
| `serial` | `true` only. No overlapping requests. |
| `status`, `fallback`, `accepted` | `ok`, `timeout`, `cancelled` or `error`; boolean for any fallback during this attempt; boolean for passing the rubric. Mark incomplete attempts unsuccessful and unaccepted. Unknown fallback or quality blocks use. |
| `ms`, `peakMiB` | Elapsed milliseconds through final delivery or failure (minimum 0.001); positive peak memory in MiB for the same defined process set and sampling method, including failures. |
| `ttftMs`, `lastTokenMs`, `outputTokens` | Milliseconds to first visible and last output token from the same start; integer output count including the first. Require at least two tokens, first at or after 0.001 ms, at least 0.001 ms apart and last by completion. For unsuccessful attempts set all three to zero, even after partial output. |

Measure with a monotonic clock. Cold starts before launching a fresh process with provisioned assets and includes load. Warm reuses a ready session after a fixed warm-up. Include queueing, conversion, transfers and final rendering. Keep acquisition, profiling and alternate cache states separate. Numeric inputs are capped at one billion.

## Read the JSON report

- `attempts` includes every row. `failures` includes timeouts and cancellations. `accepted` and `rejected` partition completed requests. `fallbacks` counts affected attempts across statuses. `peakMiB` is the maximum across all attempts.
- `timed` includes completed requests on the intended route, even rejected answers. The helper calculates median and nearest-rank p95 for elapsed time and time to first token (TTFT). Warm serial requests/s = timed count divided by summed elapsed seconds, excluding gaps, with at least two samples. Decode tokens/s = sum of tokens after the first divided by summed first-to-last seconds. Missing statistics are `null`.
- Exit **2** (`blocked`): fewer than 20 distinct trials, missing combinations, any failure, fallback or quality rejection. Use the counts to investigate. Avoid comparing success-only times here. Exit **1**: invalid input or execution error, including duplicate observations or mixed protocol IDs. Exit **0**: `synthetic-only` or `descriptive-only`.
- `performanceClaim` is always `withheld`. Twenty trials give one observation above nearest-rank p95; this is a coverage floor. Check run-to-run variation and compare against predeclared budgets separately. The tool cannot authenticate labels, detect trials omitted from every group, judge outputs, or confirm equivalent conditions. Check those against the protocol before interpreting observations. No speedup, placement, statistical confidence or release verdict follows from this report.
