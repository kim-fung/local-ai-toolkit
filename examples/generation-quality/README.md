# Offline generation quality: synthetic note questions

**Experiment.** See [all examples](../README.md).

Frozen before inference: [eight cases and answer key](Corpus.cs). Run once per selected cached Qwen revision, in order, with fresh decoder state per question. No retries or prompt selection. The first four questions form two minimal pairs: switching dates or permit decisions must switch the answer. Then test a superseded date and three unsupported claims (proposal, near-identical names, missing vote). UNKNOWN is required for insufficient evidence. Only the instruction, note and question enter the user message.

Score only the final answer. Ignore surrounding whitespace, case and one terminal period. An exact listed counterclaim is `forbidden`; any other nonmatching text, including extra claims or explanations, is `mismatch`. Empty or rejected output is `incomplete`. Only eight passes qualify. This is strict short-answer accuracy, including formatting, with no partial credit or inference about reasoning, free-form summary quality or broader model performance. No private traces, intermediate tokens or arbitrary input are requested or evaluated.

## Run from the repository root

```powershell
# Guard tests with a synthetic cache and simulated exits (PowerShell 7.2+).
pwsh -NoProfile -File examples/generation-quality/test.ps1
# Without opt-in: blocked before cache access.
pwsh -NoProfile -File examples/generation-quality/run.ps1
# With local approval: choose Small, Medium (default), or Hybrid, one per invocation.
pwsh -NoProfile -File examples/generation-quality/run.ps1 -Model Medium -RunLocal
```

Use the [cached Qwen prerequisites and storage precautions](../cached-qwen/README.md#run-from-the-repository-root) on Windows x64. The internal staging script uses the same [model pins](../cached-qwen/pins.psd1), checks the source and temporary copies and calls the [pinned runtime launcher](../ort-runtime.ps1). It removes `local-ai-toolkit/quality-<guid>` under the temporary directory on handled exit. A hard interruption can leave that copy behind. No downloads, service, account, retrieval index or additional models are required. Pins check local file identity; use only trusted assets you have permission to run. No network isolation or accelerator trace was tested.

The shared tokenizer and `Generate.Complete` run greedy decoding with CPU requested, up to 192 input and 64 generated tokens per case. The 90-second per-request check is cooperative; it cannot interrupt a hung native call or bound setup time. The public `run.ps1` prints one JSON object on stdout. Compiler diagnostics may appear on stderr. Per-case labels omit generated text. Exit codes for valid invocations:

| Exit | `status` | Meaning |
|---|---|---|
| 0 | `pass` | All eight answers matched. |
| 1 | `quality_failure` | All cases evaluated; at least one failed, including rejected or truncated answers. |
| 2 | `blocked` | Missing opt-in, prerequisite, staging, build, runtime, timeout or partial-run problem. No score. |

## First observations

Corpus, criteria and decoder interface were frozen before generation. Each revision completed once and exited **1**. The compiler warned about the System.Runtime assembly version assumption (CS1701) on each run.

| Case | Small | Medium | Hybrid |
|---|---|---|---|
| east-first | mismatch | mismatch | pass |
| east-later | mismatch | mismatch | pass |
| permit-yes | mismatch | pass | pass |
| permit-no | mismatch | mismatch | pass |
| correction | mismatch | pass | pass |
| proposal | forbidden | pass | mismatch |
| similar-name | mismatch | forbidden | mismatch |
| missing-vote | pass | pass | forbidden |
| **Passed** | **1/8** | **4/8** | **5/8** |

Each revision gave a listed counterclaim on a different unsupported question. Hybrid missed all three unsupported questions. A mismatch alone cannot distinguish a formatting error from a factual error. These small synthetic samples do not establish model rankings or acceptance for real notes.
