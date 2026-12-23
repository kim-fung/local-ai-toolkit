# Offline MiniLM benchmark

**Experiment.** See [all examples](../README.md).

Use this to estimate startup, latency, throughput and memory for a local embedding workload. Run from the repository root in PowerShell 7. The first command tests refusal, malformed measurements and the saved rows without assets or .NET compilation. The second also runs the full benchmark once and checks the output. For direct output, substitute `run.ps1` for `test.ps1` in the second command.

```powershell
pwsh -NoProfile -File examples/inference-bench/test.ps1
pwsh -NoProfile -File examples/inference-bench/test.ps1 -RunLocal -Directory "$env:TEMP/local-ai-toolkit/models"
```

Requires Windows x64 with AVX2, SDK 11.0.101, .NET 11.0.1 and the [cached runtime files](../ort-runtime.ps1). Supply an existing [Compare pack](../pretrained/README.md) on fixed local storage outside the checkout. The launcher checks the manifest size and SHA-256 of both exports and the vocabulary before and after copying, compiles once with the shared `Retrieval.cs`, and removes temporary files on normal exit. No restore, download, trace or user text. Exit 2 indicates a blocked prerequisite or missing opt-in; discard incomplete runs.

## Reading a run

- Four adjacent pairs, one fresh process at a time, alternate FP32-first and Compact-first. Each worker requests CPU, disables ORT telemetry and uses one session with intra/inter-op threads set to 1/1. Placement is unverified. Keep background load and power conditions similar across runs.
- `coldMs` starts inside the worker before reading the verified copies and ends after the first short embedding. It includes runtime initialization, `sessionMs` (constructor), encoder setup and `firstMs` (first encode). Excludes staging, compilation and process launch. File caches may already be warm.
- Batch one: repeat the synthetic eight-piece question once or 16 times, plus two special tokens. Each worker runs both lengths sequentially and with up to two simultaneous calls sharing the session. Length and load order vary across pairs. `observed` counts peak overlapping request scopes; scheduling can serialize calls.
- Each case discards four warm-ups and measures 20 calls. Nearest-rank p50/p95 include tokenization, inference, pooling and validation, excluding dispatch wait. Requests/s divides 20 by elapsed wall seconds including dispatch. The p95 is only the 19th sorted sample. Compare corresponding rows across pairs and inspect spread before drawing conclusions.
- `peakWorkingSetMiB` covers the worker through all cases, including retained graph bytes, runtime and shared pages. It cannot isolate model allocations or individual cases.

## Recorded run

Windows x64, 32 logical CPUs visible, .NET 11.0.1, ORT 1.28.3. Ranges across four workers per export; every limit-two case observed overlap. Compilation emitted CS1701 for the managed runtime's System.Runtime 8 reference against 11. All workers completed.

The [redacted worker rows](workers.txt) retain only `pair=` lines in execution order. Each worker contributes one startup row, four warm cases and one peak row. The offline check verifies the 48 rows, positive fixed-precision fields, component sum within cold time (1 µs rounding allowance), and 32 × 20 = 640 measured calls. Read positions 10 and 19 (one-based) of each `sortedMs` list to audit p50 and p95. Each range below is the minimum and maximum of four corresponding worker values. Throughput uses elapsed wall time; overlapping request durations cannot reconstruct it.

| Export | Cold ms | Session ms | First ms | Peak working set MiB |
| --- | ---: | ---: | ---: | ---: |
| FP32 | 351.161–417.157 | 174.454–191.310 | 17.582–20.876 | 266.90–267.11 |
| Compact | 304.845–361.741 | 154.940–189.995 | 15.215–18.807 | 116.89–120.15 |

| Export | Tokens | Limit | p50 ms | p95 ms | Requests/s |
| --- | ---: | ---: | ---: | ---: | ---: |
| FP32 | 10 | 1 | 4.538–5.204 | 4.844–6.067 | 189.43–217.00 |
| FP32 | 10 | 2 | 4.939–5.380 | 5.268–5.751 | 363.64–399.17 |
| FP32 | 130 | 1 | 41.554–42.172 | 42.739–47.686 | 23.05–23.85 |
| FP32 | 130 | 2 | 41.037–44.381 | 41.874–52.337 | 43.10–48.56 |
| Compact | 10 | 1 | 2.913–3.082 | 3.086–3.615 | 311.21–338.91 |
| Compact | 10 | 2 | 2.770–3.817 | 2.934–4.126 | 513.05–713.37 |
| Compact | 130 | 1 | 31.221–31.847 | 32.763–36.922 | 31.08–31.81 |
| Compact | 130 | 2 | 31.069–33.965 | 31.332–38.580 | 57.30–64.21 |

**Run-to-run variability:** an earlier summary reported 704.11–734.13 requests/s for Compact at 10 tokens and limit two, versus 513.05–713.37 here. The earlier run predates sorted sample output and is excluded from the tables and saved rows. These runs do not isolate the cause of the variation.

Synthetic repetition, shared machine load, JIT, cache state and scheduling limit generalization. These observations establish no deployment threshold or retrieval quality guarantee. Check [retrieval behavior](../pretrained/retrieval.md) separately before switching exports or rebuilding an index.
