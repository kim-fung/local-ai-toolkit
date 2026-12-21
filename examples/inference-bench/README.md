# Offline MiniLM benchmark

Use this to estimate startup, latency, throughput and memory for a local embedding workload. Run from the repository root in PowerShell 7. The first command tests refusal without assets or .NET compilation. The second runs the full benchmark once and checks the output. For direct output, substitute `run.ps1` for `test.ps1` in the second command.

```powershell
pwsh -NoProfile -File examples/inference-bench/test.ps1
pwsh -NoProfile -File examples/inference-bench/test.ps1 -RunLocal -Directory "$env:TEMP/windows-local-ai/models"
```

Requires Windows x64 with AVX2, SDK 11.0.101, .NET 11.0.1 and the [cached runtime files](../ort-runtime.ps1). Supply an existing [Compare pack](../pretrained/README.md) on fixed local storage outside the checkout. The launcher checks the manifest size and SHA-256 of both exports and the vocabulary before and after copying, compiles once with the shared `Retrieval.cs`, and removes temporary files on normal exit. No restore, download, trace or user text. Exit 2 indicates a blocked prerequisite or missing opt-in; discard incomplete runs.

## Reading a run

- Four adjacent pairs, one fresh process at a time, alternate FP32-first and Compact-first. Each worker requests CPU, disables ORT telemetry and uses one session with intra/inter-op threads set to 1/1. Placement is unverified. Keep background load and power conditions similar across runs.
- `coldMs` starts inside the worker before reading the verified copies and ends after the first short embedding. It includes runtime initialization, `sessionMs` (constructor), encoder setup and `firstMs` (first encode). Excludes staging, compilation and process launch. File caches may already be warm.
- Batch one: repeat the synthetic eight-piece question once or 16 times, plus two special tokens. Each worker runs both lengths sequentially and with up to two simultaneous calls sharing the session. Length and load order vary across pairs. `observed` counts peak overlapping request scopes; scheduling can serialize calls.
- Each case discards four warm-ups and measures 20 calls. Nearest-rank p50/p95 include tokenization, inference, pooling and validation, excluding dispatch wait. Requests/s divides 20 by elapsed wall seconds including dispatch. The p95 is only the 19th sorted sample. Compare corresponding rows across pairs and inspect spread before drawing conclusions.

## One local observation

Windows x64, 32 logical CPUs visible, .NET 11.0.1, ORT 1.28.3. Ranges across four workers per export; every limit-two case observed overlap. Compilation emitted CS1701 for the managed runtime's System.Runtime 8 reference against 11. All workers completed.

| Export | Cold ms | Peak working set MiB | 10 tokens requests/s (1 / 2) | 130 tokens requests/s (1 / 2) |
| --- | ---: | ---: | ---: | ---: |
| FP32 | 341.0–420.6 | 266.85–267.49 | 200.90–214.63 / 369.97–390.46 | 23.10–24.47 / 44.18–48.49 |
| Compact | 302.1–328.3 | 117.51–119.04 | 347.15–370.67 / 704.11–734.13 | 31.69–32.42 / 62.67–64.53 |

Synthetic repetition, shared machine load, JIT, cache state and scheduling limit generalization. These observations establish no deployment threshold or retrieval quality guarantee. Check [retrieval behavior](../pretrained/retrieval.md) separately before switching exports or rebuilding an index.
