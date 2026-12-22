# winai · project-local PowerShell CLI

Run `./winai` in an interactive terminal for nine guided choices. `./winai menu` requests the menu explicitly. Press Enter to leave; menu choices only print information or previews. With redirected streams the no-argument command retains its script-friendly help. For the first offline result, `./winai demo --run-local` compiles the bundled C# search adapter in memory and searches three fictional notices without model or network access. The optional [compiled launcher](compiled-cli.md) forwards to the same script and can generate completion source without modifying a profile.

Open PowerShell 7 on Windows in a trusted checkout. `./` means the current directory. PowerShell resolves `./winai` to [winai.ps1](../winai.ps1); `.ps1` identifies a PowerShell script. No PATH or profile change is needed. Installing a skill does not install this command. Existing scripts using [wlai.ps1](../wlai.ps1) forward their arguments and exit codes to the same implementation.

For automation or another shell with PowerShell 7 installed, use `pwsh -NoProfile -NonInteractive -File ./winai.ps1 help` with the desired command in place of `help`. Windows-specific operations still require Windows. Commands and options are case-insensitive; spell out each option once, after the command words. Quote paths with spaces.

```powershell
./winai help
./winai models list
./winai examples list
```

Each execution grant applies to one invocation. Without its grant, a change or run prints a **dry run**. Read-only checks execute immediately. A preview can reject invalid paths or project state; it does not establish runtime readiness. `./winai guide` asks for a goal and prints instructions only. Use `guide -Goal search` for noninteractive help. Other goals: `existing`, `install`, `winui`, `vision`, `chat`, `performance`, `release`.

## Toolkit commands

Use `--version` for the checkout version. Full long options such as `--host-name`, `--run-local` and `--inspect-markers` map to `-HostName`, `-RunLocal` and `-InspectMarkers`. Abbreviations and duplicates are rejected. `--help` displays the command list. Start with `./winai setup` for a no-write checklist.

| Command after `./winai` | Scope |
|---|---|
| `new knowledge --framework winui --destination PATH` | [Preview a starter](starters.md). Only `--apply` creates files. |
| `add search --framework dotnet --project PATH` | Preview a sibling project to avoid inserting files into the existing app's build. `--apply` creates the sibling. |
| `plan search --project PATH --inspect-project` | Read one supported root manifest, identify framework and provider hints, then print the route and applicable change ID. |
| `add search --project PATH --integrate --plan` | Preview one of [ten in-project adapter types](integration.md). Use `--apply --expected-plan ID` in place of `--plan` after review. Include `--undo` in both invocations to move aside the unchanged adapter. |
| `validate --project PATH` | Read the starter marker and compare expected inputs against this checkout. Extra files and runtime readiness are outside the check. |
| `build --project PATH --feed FEED --apply` | Build a trusted generated WinUI project. Omit `--feed` for .NET and Electron. |
| `run --project PATH --run-local --smoke` | Exercise a generated starter without inference. Omit `--smoke` to launch its default behavior. Review the destination and its build environment first. |
| `devices` | Preview redacted inventory; `--inspect` reads it. No execution trace or inference. |
| `explain --goal chat --provider Ollama` | Same fit and alternative explanation as `recommend`. |
| `models search --task chat`, `models info --model minilm`, `models recommend --task chat --memory 8GB`, `providers`, `compare --model qwen2.5-0.5b --other smollm2-135m` | Consult the [local catalog](catalog.md). No scans, remote lookup or acquisition. |
| `agents list`, `agents check --host-name VSCode` | Show [host routes](host-routes.md). `agents install` and `agents verify` use the existing `install` and `doctor` arguments and supported manager names. |
| `export --destination PATH.json` | Preview creating a **blank** redacted report template. `--apply` creates a new file. No data collection, overwrite or upload. |
| `examples run explorer --run-local` | Launch the prebuilt [Local AI Explorer](../examples/local-ai-explorer/README.md). Model requests require separate in-app action. |
| `examples run assistant`, `examples run studio`, `examples run meeting` | Preview a native example. Only add `--run-local` to launch after reviewing and building it. The assistant can reopen previously saved libraries. |

## Start with an existing project

```powershell
./winai guide -Goal existing
./winai init -Goal ocr -Provider LocalOCR -HostName Codex
./winai analyze -Project 'C:\work\sample'
./winai diagnose -Issue quality
```

For a new Windows desktop project, use `./winai guide -Goal winui`. To print a [target test plan](target-qualification.md), run `./winai qualify -Target winui` or choose `ocr`, `cpu`, `gpu`, `npu` or `foundry`. The plan is unverified until the approved checks have actually run. This command accepts no execution flags.

`init` prints an integration plan, not a scaffold. All options are optional. Choose a `recommend` goal below, name your current provider with that goal, and optionally select a host for a skill preview. Nothing is installed. For a receipt app, for example, first test recognition on synthetic receipts and keep manual correction available.

`analyze` previews the scope without accessing the path. `--inspect-markers` checks metadata for five known paths only. `--inspect-project` lists root names and reads one supported manifest to identify the stack. Use one scope at a time. `./winai plan search --project 'C:\work\sample' --inspect-project` adds a reviewable integration plan. See [apply and undo](integration.md) for the distinct `add search --integrate` route. It requires an explicit review step and never runs project scripts.

`--json` on `analyze`, `plan` and `add ... --integrate --plan` emits a `winai-preview-1` response with `command`, `capability`, `inspected`, `planId` and `messages` on success. On an inspection or planning failure (exit 1), read `error` and expect a null `planId`. Syntax errors (exit 2) still go to stderr. A null ID cannot authorize an edit. Keep the record private because it can include paths. Review the actual source and plan before giving the separate apply command. JSON is refused on writes.

`diagnose` suggests the next check without running it. Select `setup` (default), `assets`, `quality`, `speed` or `skill` with `-Issue`. For example, separate a retrieval miss from an incorrect generated answer before changing models.

## Match a model to a task

```powershell
./winai models compatibility -Model compact -Goal search
./winai models compatibility -Model Medium -Goal knowledge
```

This compares **example roles**, not installed files or hardware. `vision` is for fixed labels; `search` and `compact` are retrieval packs. `Small`, `Medium` and `Hybrid` are Qwen generation choices for `chat`. The `knowledge` runner needs both `search` (FP32) and one Qwen choice; Compact is not interchangeable there. A partial fit or unsupported pairing is still a completed advisory lookup (exit 0), not a readiness signal. Verify assets separately below.

## Choose a route and check prerequisites

```powershell
./winai recommend
./winai recommend -Goal knowledge
./winai recommend -Goal chat -Provider Ollama
./winai readiness
./winai report
```

`readiness` prints a checklist. **Only after approving both checks**, run `./winai readiness -Inspect`. This runs [Windows inventory](../plugins/windows-local-ai/skills/windows-local-ai/scripts/inspect-windows.ps1) and the [SDK binding check](binding-checks.md). It prints machine hints, reads local SDK and package caches and compiles guide fragments in temporary storage. Missing prerequisites can return 2. Model availability, actual acceleration and application readiness still require separate tests. Neither command starts inference.

`report` prints instructions for a manual summary. It reads no previous output and writes no report file. Share only reviewed aggregate results; omit prompts, documents, paths, identifiers and raw logs.

## Manage one project skill

Use an existing local Windows project. Choose `OpenCode`, `Copilot`, `Claude` or `Codex`. `-Skill` defaults to `windows-local-ai`; use the same exact skill ID throughout the lifecycle. Replace the sample paths before running these commands.

```powershell
./winai install -Project 'C:\work\sample' -HostName Codex
./winai doctor -Project 'C:\work\sample' -HostName Codex
./winai update -Project 'C:\work\sample' -HostName Codex
./winai rollback -Project 'C:\work\sample' -HostName Codex
./winai uninstall -Project 'C:\work\sample' -HostName Codex
```

Review paths, hashes and changes. Append **`-Apply`** only to the specific change you approve. `doctor` checks a managed copy against the checkout and rejects `-Apply`. It fails before the first installation. Rollback can remove a first installation or restore an older copy. Uninstall retains project history. See [project manager](project-manager.md) for backups, recovery and host discovery limits.

## Verify staged assets and preview examples

`models list` describes the reviewed manifest. To check local filenames, lengths and SHA-256 digests, choose `vision`, `search`, `compact` or `all`. Use a trusted, unlinked directory outside the checkout. Verification reads only the selected files; it does not certify licenses or runtime compatibility.

```powershell
./winai models verify vision -Directory 'C:\fixtures\models'
./winai models verify search -Directory 'C:\fixtures\models'
./winai examples run vision -Directory 'C:\fixtures\models'
./winai examples run search -Directory 'C:\fixtures\models'
```

Append **`-RunLocal`** to one `examples run` command to authorize temporary copies, compilation and local inference. Vision classifies generated drawings. Search uses the FP32 Retrieval task to rank fictional articles. Both require Windows x64 and the [pretrained runner's cached prerequisites](../examples/pretrained/README.md). Missing assets or runtime components stop execution. `compact` is a `models verify` selection; for Compact inference choose `examples run documents -Model Compact` or `benchmark local`.

## Larger local examples

All three workflows require Windows x64, the pinned .NET SDK 11.0.101, .NET 11.0.1 and [cached runtime DLLs](../examples/ort-runtime.ps1), including the lexical document evaluation. Compact and `benchmark local` also require AVX2. Only the explicit grants below enable these workloads.

```powershell
./winai examples run documents -Model Compact
./winai examples run qwen -Model Medium
./winai benchmark local -Directory 'C:\fixtures\models'
```

These commands preview by default. Append `-RunLocal` only for the selected approved workload. [Document search](../examples/document-search/README.md) accepts `Lexical`, `FP32` or `Compact` and evaluates a synthetic corpus using a temporary store. Neural modes expect the existing pack at the documented temporary path. [Qwen](../examples/cached-qwen/README.md) accepts `Small`, `Medium` or `Hybrid` and uses the matching cached files for three fixed synthetic requests. A failed exact-copy check returns 1, even when both other generations complete. The [local benchmark](../examples/inference-bench/README.md) runs eight fresh CPU workers sequentially using both MiniLM exports. It is separate from the synthetic benchmark below.

## Knowledge and evaluation

To try the native [WinUI 3 Office guide](../examples/winui-local-ai/README.md), preview `./winai examples run winui`. After building it yourself in the trusted Windows x64 checkout, add `-RunLocal` to open the window. This grants launch only. The command uses the fixed Release output, has no custom path option and does not build or install anything. Exit 0 on launch indicates the process started. Use the separate smoke checks to verify interaction and optional MiniLM ranking.

Preview each workload separately:

```powershell
./winai examples run knowledge
./winai evaluate retrieval
./winai evaluate generation
```

Use **`-RunLocal`** only for an approved workload. The commands below permit local execution, including temporary compilation and use of cached assets. Review the indicated runner first. If prerequisites are missing, stop and review the requirements; these commands do not fetch missing files.

| Approved command after `./winai` | Runner and scope |
| --- | --- |
| `examples run knowledge -Model Medium -RunLocal` | `examples/knowledge/run.ps1 -Model Medium -RunLocal` retrieves evidence and generates an answer. `Medium` is the default; `Small` and `Hybrid` select other cache entries. |
| `evaluate retrieval -RunLocal` | [Retrieval quality](../examples/retrieval-quality/README.md) runs both exports. Exit 0 means the experiment completed. Read the separate qualification results. |
| `evaluate generation -RunLocal` | [Generation quality](../examples/generation-quality/README.md) runs eight fixed questions on Medium. Select another cache with `-Model Small` or `-Model Hybrid`. Quality failures return 1. The separate `examples/cached-qwen/test.ps1 -RunLocal` regression checks previously observed outcomes, including a known Small miss. |

## Benchmark, test and package

```powershell
./winai benchmark
./winai test
./winai package -Destination 'C:\builds\new-release'
```

| Append to the matching command | Effect |
| --- | --- |
| `-RunBenchmark` | Writes temporary JSON and runs the [performance lab](../examples/performance-lab/README.md) on invented observations. The `synthetic-only` result makes no hardware performance claim. |
| `-RunTests` | Runs [test-all.ps1](../tools/test-all.ps1) with `-SkipExamples`, including temporary fixtures and packaging checks. Skips Node and .NET examples. Requires Git and committed package inputs. |
| `-WritePackages` | Runs [package-all.ps1](../tools/package-all.ps1) from committed Git inputs. Creates parent directories, temporary build files, archives and `SHA256SUMS`. Choose a new local directory outside the checkout without links. Nothing is published. |

## Automation

Inspect `$LASTEXITCODE` immediately after each command. `0` means the requested operation or preview succeeded. `1` indicates a failure such as a missing asset, digest mismatch or failed check. `2` means `USAGE:` (invalid syntax or unsupported options) or a blocked runner (`BLOCKED:` or a blocked benchmark gate). Explicit child exit codes propagate. A successful preview grants no permission to a later invocation.

Run `pwsh -NoProfile -NonInteractive -File ./tools/test-cli.ps1` for isolated CLI checks. These use temporary fixtures and stand-ins for grants that would modify projects, run models, build packages or recursively invoke the suite.
