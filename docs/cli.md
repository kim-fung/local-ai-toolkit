# Optional PowerShell CLI

Run [wlai.ps1](../wlai.ps1) from a trusted checkout with PowerShell 7. The CLI stays in the checkout; installing a skill does not install a command. Use a fresh process as shown. Commands and options are case-insensitive; spell out each option once, after the command words. Quote paths with spaces.

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 help
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 models list
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 examples list
```

Each execution grant applies to one invocation. Without its grant, a change or run prints a **dry run**. Read-only checks execute immediately. A preview can reject invalid paths or project state; it does not establish runtime readiness. No download, service, custom input or arbitrary script option is exposed. `pwsh -NoProfile -File ./wlai.ps1 guide` asks for a goal and prints instructions only. Use `guide -Goal search` for noninteractive help. Other goals: `install`, `vision`, `chat`, `performance`, `release`.

## Start with an existing project

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 guide -Goal existing
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 init -Goal ocr -Provider LocalOCR -HostName Codex
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 analyze -Project 'C:\work\sample'
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 diagnose -Issue quality
```

`init` prints an integration plan, not a scaffold. All options are optional. Choose a `recommend` goal below, name your current provider with that goal, and optionally select a host for a skill preview. Nothing is installed. For a receipt app, for example, first test recognition on synthetic receipts and keep manual correction available.

`diagnose` suggests the next check without running it. Select `setup` (default), `assets`, `quality`, `speed` or `skill` with `-Issue`. For example, separate a retrieval miss from an incorrect generated answer before changing models.

## Match a model to a task

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 models compatibility -Model compact -Goal search
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 models compatibility -Model Medium -Goal knowledge
```

This compares **example roles**, not installed files or hardware. `vision` is for fixed labels; `search` and `compact` are retrieval packs. `Small`, `Medium` and `Hybrid` are Qwen generation choices for `chat`. The `knowledge` runner needs both `search` (FP32) and one Qwen choice; Compact is not interchangeable there. A partial fit or unsupported pairing is still a completed advisory lookup (exit 0), not a readiness signal. Verify assets separately below.

## Choose a route and check prerequisites

```powershell
pwsh -NoProfile -File ./wlai.ps1 recommend
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 recommend -Goal knowledge
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 recommend -Goal chat -Provider Ollama
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 readiness
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 report
```

`readiness` prints a checklist. **Only after approving both checks**, run `pwsh -NoProfile -NonInteractive -File ./wlai.ps1 readiness -Inspect`. This runs [Windows inventory](../plugins/windows-local-ai/skills/windows-local-ai/scripts/inspect-windows.ps1) and the [SDK binding check](binding-checks.md). It prints machine hints, reads local SDK and package caches and compiles guide fragments in temporary storage. Missing prerequisites can return 2. Model availability, actual acceleration and application readiness still require separate tests. Neither command starts inference.

`report` prints instructions for a manual summary. It reads no previous output and writes no report file. Share only reviewed aggregate results; omit prompts, documents, paths, identifiers and raw logs.

## Manage one project skill

Use an existing local Windows project. Choose `OpenCode`, `Copilot`, `Claude` or `Codex`. `-Skill` defaults to `windows-local-ai`; use the same exact skill ID throughout the lifecycle. Replace the sample paths before running these commands.

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 install -Project 'C:\work\sample' -HostName Codex
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 doctor -Project 'C:\work\sample' -HostName Codex
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 update -Project 'C:\work\sample' -HostName Codex
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 rollback -Project 'C:\work\sample' -HostName Codex
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 uninstall -Project 'C:\work\sample' -HostName Codex
```

Review paths, hashes and changes. Append **`-Apply`** only to the specific change you approve. `doctor` checks a managed copy against the checkout and rejects `-Apply`. It fails before the first installation. Rollback can remove a first installation or restore an older copy. Uninstall retains project history. See [project manager](project-manager.md) for backups, recovery and host discovery limits.

## Verify staged assets and preview examples

`models list` describes the reviewed manifest. To check local filenames, lengths and SHA-256 digests, choose `vision`, `search`, `compact` or `all`. Use a trusted, unlinked directory outside the checkout. Verification reads only the selected files; it does not certify licenses or runtime compatibility.

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 models verify vision -Directory 'C:\fixtures\models'
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 models verify search -Directory 'C:\fixtures\models'
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 examples run vision -Directory 'C:\fixtures\models'
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 examples run search -Directory 'C:\fixtures\models'
```

Append **`-RunLocal`** to one `examples run` command to authorize temporary copies, compilation and local inference. Vision classifies generated drawings. Search uses the FP32 Retrieval task to rank fictional articles. Both require Windows x64 and the [pretrained runner's cached prerequisites](../examples/pretrained/README.md). Missing assets or runtime components stop execution. `compact` is a `models verify` selection; for Compact inference choose `examples run documents -Model Compact` or `benchmark local`.

## Larger local examples

All three workflows require Windows x64, the pinned .NET SDK 11.0.101, .NET 11.0.1 and [cached runtime DLLs](../examples/ort-runtime.ps1), including the lexical document evaluation. Compact and `benchmark local` also require AVX2. Only the explicit grants below enable these workloads.

```powershell
pwsh -NoProfile -File ./wlai.ps1 examples run documents -Model Compact
pwsh -NoProfile -File ./wlai.ps1 examples run qwen -Model Medium
pwsh -NoProfile -File ./wlai.ps1 benchmark local -Directory 'C:\fixtures\models'
```

These commands preview by default. Append `-RunLocal` only for the selected approved workload. [Document search](../examples/document-search/README.md) accepts `Lexical`, `FP32` or `Compact` and evaluates a synthetic corpus using a temporary store. Neural modes expect the existing pack at the documented temporary path. [Qwen](../examples/cached-qwen/README.md) accepts `Small`, `Medium` or `Hybrid` and uses the matching cached files for three fixed synthetic requests. A failed exact-copy check returns 1, even when both other generations complete. The [local benchmark](../examples/inference-bench/README.md) runs eight fresh CPU workers sequentially using both MiniLM exports. It is separate from the synthetic benchmark below.

## Knowledge and evaluation

Preview each workload separately:

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 examples run knowledge
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 evaluate retrieval
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 evaluate generation
```

Use **`-RunLocal`** only for an approved workload. The commands below permit local execution, including temporary compilation and use of cached assets. Review the indicated runner first. If prerequisites are missing, stop and review the requirements; these commands do not fetch missing files.

| Approved command after `pwsh -NoProfile -NonInteractive -File ./wlai.ps1` | Runner and scope |
| --- | --- |
| `examples run knowledge -Model Medium -RunLocal` | `examples/knowledge/run.ps1 -Model Medium -RunLocal` retrieves evidence and generates an answer. `Medium` is the default; `Small` and `Hybrid` select other cache entries. |
| `evaluate retrieval -RunLocal` | [Retrieval quality](../examples/retrieval-quality/README.md) runs both exports. Exit 0 means the experiment completed. Read the separate qualification results. |
| `evaluate generation -RunLocal` | [Generation quality](../examples/generation-quality/README.md) runs eight fixed questions on Medium. Select another cache with `-Model Small` or `-Model Hybrid`. Quality failures return 1. The separate `examples/cached-qwen/test.ps1 -RunLocal` regression checks previously observed outcomes, including a known Small miss. |

## Benchmark, test and package

```powershell
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 benchmark
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 test
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 package -Destination 'C:\builds\new-release'
```

| Append to the matching command | Effect |
| --- | --- |
| `-RunBenchmark` | Writes temporary JSON and runs the [performance lab](../examples/performance-lab/README.md) on invented observations. The `synthetic-only` result makes no hardware performance claim. |
| `-RunTests` | Runs [test-all.ps1](../tools/test-all.ps1) with `-SkipExamples`, including temporary fixtures and packaging checks. Skips Node and .NET examples. Requires Git and committed package inputs. |
| `-WritePackages` | Runs [package-all.ps1](../tools/package-all.ps1) from committed Git inputs. Creates parent directories, temporary build files, archives and `SHA256SUMS`. Choose a new local directory outside the checkout without links. Nothing is published. |

## Automation

Inspect `$LASTEXITCODE` immediately after each command. `0` means the requested operation or preview succeeded. `1` indicates a failure such as a missing asset, digest mismatch or failed check. `2` means `USAGE:` (invalid syntax or unsupported options) or a blocked runner (`BLOCKED:` or a blocked benchmark gate). Explicit child exit codes propagate. A successful preview grants no permission to a later invocation.

Run `pwsh -NoProfile -NonInteractive -File ./tools/test-cli.ps1` for isolated CLI checks. These use temporary fixtures and stand-ins for grants that would modify projects, run models, build packages or recursively invoke the suite.
