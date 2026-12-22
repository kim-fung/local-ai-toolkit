# Offline generation quality: synthetic note questions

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

The shared tokenizer and `Generate.Complete` run greedy decoding with CPU requested, up to 192 input and 64 generated tokens per case. The 90-second per-request check is cooperative; it cannot interrupt a hung native call or bound setup time. The public `run.ps1` prints one JSON object on stdout. Compiler diagnostics may appear on stderr. Per-case labels omit generated text. Exit codes for valid invocations:

| Exit | `status` | Meaning |
|---|---|---|
| 0 | `pass` | All eight answers matched. |
| 1 | `quality_failure` | All cases evaluated; at least one failed, including rejected or truncated answers. |
| 2 | `blocked` | Missing opt-in, prerequisite, staging, build, runtime, timeout or partial-run problem. No score. |

## First observations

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
