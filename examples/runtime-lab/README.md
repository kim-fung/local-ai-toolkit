# Runtime lab: reuse or reload?

**Experiment.** See [all examples](../README.md).

From the repository root, PowerShell 7.4+:

```powershell
pwsh -NoProfile -File examples/runtime-lab/test.ps1            # guards only
pwsh -NoProfile -File examples/runtime-lab/test.ps1 -RunLocal  # three local launches
```

The second command requires the [cached Qwen prerequisites](../cached-qwen/README.md) for both Small and Medium, including the exact cached DLLs and local SDK checked by [the shared launcher](../ort-runtime.ps1). Windows x64 only. Allow several GiB of memory and temporary disk. Models are hash checked, copied one at a time, rechecked and removed after each launch. No restore, download, service, trace, prompt argument or saved transcript. The request is fixed. The 60 s watchdog covers the benchmark executable, not staging, compilation or a stalled OS; the 120 s budget checks between launches only.

Read [the preregistered protocol](METHOD.md) before comparing. `routeMs` includes the whole child launch. Request columns are generated tokens, first step ms, total ms, post-first tokens/s. `wall` is pair ms; `cancel` is callback-to-unwind ms. `metrics` is session load ms, working set before and after construction and process peak in MiB, then estimated non-worker CPU %. Only numeric rows and fixed status labels are published. Child exits: 1 failure, 2 blocked, 3 watchdog; the suite exits nonzero for any failed, skipped or incomplete route. Do not interpret missing samples as zero.

## Recorded run — 2026-12-22 03:16 UTC (host clock)

The in-process watchdog is best effort. A stalled process can exceed both budgets because the parent waits synchronously. Overlapping requests do not establish parallel native kernels. Cancellation timing measures unwinding from a cooperative callback, not forced interruption of an in-flight native call.

Windows x64, 32 logical processors visible, shared host. **All three attempts noisy** (>10% non-worker CPU). No retries, skips or failures. These are rounded observations, not baselines or performance gates.

| Route | Whole ms | Session ms | First step / total ms | Tokens | Before / loaded / peak MiB | Other CPU |
|---|---:|---:|---:|---:|---:|---:|
| Small | 18751 | 4698.85 | 414.42 / 947.53 | 19 | 113.7 / 536.3 / 641.0 | 76.38% |
| Medium | 38095 | 2855.94 | 1419.01 / 2834.36 | 20 | 113.7 / 1871.2 / 2176.4 | 67.21% |
| Small return | 10292 | 1387.31 | 312.24 / 637.48 | 19 | 113.7 / 536.5 / 617.0 | 36.00% |

Warm serial medians [min–max], n=3 per reused session:

| Route | First step ms | Total ms | Post-first tokens/s |
|---|---:|---:|---:|
| Small | 475.38 [430.36–501.53] | 982.98 [913.20–990.59] | 37.28 [34.94–37.39] |
| Medium | 1587.02 [1574.91–2005.24] | 3247.03 [2925.66–3698.34] | 11.45 [11.22–14.07] |

| Route | Pair 1 first / total ms | Pair 2 first / total ms | Pair wall ms | Cancel unwind ms | Recovery first / total ms |
|---|---:|---:|---:|---:|---:|
| Small | 537.20 / 1081.98 | 637.45 / 1144.37 | 1144.93 | 0.321 | 380.14 / 792.38 |
| Medium | 3180.88 / 5253.02 | 2761.03 / 5115.58 | 5253.65 | 0.319 | 2098.20 / 3376.19 |

Both pairs overlapped and both sessions produced their original answer after cancellation. Reuse avoided reloading weights but did not reliably shorten the first decoder step. Both Medium callers waited over five seconds for completion, versus a 3.25 s serial median. Small used less peak memory here. The same Small session construction took 4.70 s initially and 1.39 s on return while background load changed sharply: do not rank cold starts from this run. CPU noise is an interval estimate, not a trace of other processes, disk contention or thermal state.
