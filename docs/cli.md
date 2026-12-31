# lait · project-local PowerShell CLI

Run `./lait` in an interactive terminal for nine guided choices. `./lait menu` requests the menu explicitly. Press Enter to leave; menu choices only print information or previews. With redirected streams the no-argument command retains its script-friendly help. The optional [compiled launcher](compiled-cli.md) forwards to the same script and can generate completion source without modifying a profile.

Open PowerShell 7.4+ on Windows in a trusted checkout. `./` means the current directory. PowerShell resolves `./lait` to [lait.ps1](../lait.ps1); `.ps1` identifies a PowerShell script. No PATH or profile change is needed. Installing a skill does not install this command. The long form [local-ai-toolkit.ps1](../local-ai-toolkit.ps1) forwards literal arguments and exit codes. See [migration notes](upgrade.md#existing-checkouts-and-skills).

For automation or another shell with PowerShell 7.4+ installed, use `pwsh -NoProfile -NonInteractive -File ./lait.ps1 help` with the desired command in place of `help`. Windows-specific operations still require Windows. Commands and options are case-insensitive; spell out each option once, after the command words. Quote paths with spaces.

## Choose a setup checklist

From the trusted checkout root on Windows with PowerShell 7.4+, run `./lait setup` for the overview or choose one goal. **Setup prints instructions only.** It does not inspect your machine, write files, download packages or run the listed commands. Review and approve each step separately. Stop on a nonzero exit.

| Command | What you need and what to expect after following the steps |
| --- | --- |
| `./lait setup --goal demo` | No separate SDK or model. Expect notice 2 and one intentional miss. |
| `./lait setup --goal dotnet` | .NET SDK 9 or later for build and smoke. Expect `PASS: synthetic provider replies`. |
| `./lait setup --goal electron` | Node 22+ for build and smoke. Expect `PASS: search example` from [Node checks](../templates/electron/README.md), not a desktop window. |
| `./lait setup --goal explorer` | Windows x64, x64 .NET 10 or 11 SDK, Windows SDK target 10.0.26100.0 and eight separately staged archives. Find the ferry time in [Explorer](../examples/local-ai-explorer/README.md). |

For either starter, replace `C:\work\Guide` throughout with a new private path outside the checkout. If tools are missing, stop after validation and try the demo. For Explorer, follow the [offline feed instructions](../examples/winui-local-ai/README.md) before building. Check the staged files from the checkout root:

```powershell
pwsh -NoProfile -File ./examples/winui-local-ai/check-feed.ps1 -Directory "$PWD/examples/winui-local-ai/.local/feed"
```

Require exit 0 and `8/8` matches. This checks sizes and SHA-256, not signatures or SDK readiness. Request approved replacements for missing or mismatched archives and recheck. The separate build verifies signatures.

For automation, `./lait setup --goal explorer --json` emits one `lait-setup-1` object with `command`, `goal`, `notice`, `prerequisites`, ordered `steps`, `expected`, `recovery`, `inspected: false` and `readiness: "unknown"`. Exit 0 means instructions were printed, not that prerequisites passed. Never execute `steps` automatically. `--json` requires a goal. Invalid goals, duplicates and unsupported flags (including `--inspect`, `--apply` and `--run-local`) return usage on stderr and exit 2.

## First offline result

Start at the root of a trusted, unlinked local checkout in a fresh PowerShell 7.4+ session on Windows. If `pwsh` is unavailable or scripts are blocked, stop and use an approved environment. Do not bypass policy. You don't need to install a skill, configure a provider, inspect devices or stage a model.

```powershell
./lait setup
./lait readiness --demo
./lait demo
```

`setup` prints instructions. `readiness --demo` checks metadata for the bundled [C# adapter](../src/SearchAdapter/LocalSearch.cs) and its directories under the checkout, not file contents, integrity or compilation. `demo` previews the test. Only after reviewing the source and approving local execution, run **`./lait demo --run-local`**. It compiles in memory and checks both outcomes against three fictional notices, without a separate SDK, network or personal data:

```text
garage charging: Charging is available in the garage. [notice 2]
swimming pool: No matching notice.
```

The miss is intentional. The demo checks keyword search only. Each approved run starts a fresh local PowerShell child process without a profile, compiles the selected adapter in memory, checks both results and exits. After restoring the trusted source, retry in the same terminal. The readiness and preview commands skip compilation.

### Automation and recovery

Use `pwsh -NoProfile -NonInteractive -File ./lait.ps1 readiness --demo --json` in a fresh process. Replace the command after the script name with `demo --json` for a preview or, **only with separate permission**, `demo --run-local --json` for execution. Each emits one `lait-demo-1` JSON object with `command`, `status`, boolean `verified`, `detail` and `next`. Branch on exit code and status, never execute `next` automatically. Only `verified: true` with exit 0 confirms both results.

| Status | Exit | Next step |
|---|---|---|
| `source_present` | 0 | Review the source and preview. Nothing was compiled. |
| `preview` | 0 | No prerequisite check or execution. Stop here unless approved. |
| `source_unavailable` | 1 | Missing, empty, inaccessible or linked input. Restore a complete trusted copy of the same revision in a new local folder; repeat `readiness --demo`. |
| `execution_failed` | 1 | Compilation, execution or expected result failed. Check source revision and compilation policy in a fresh approved session. If still blocked, keep the manual workflow; no service fallback. |
| `verified` | 0 | Both synthetic checks passed. Text and JSON suggest the same preview: `./lait new search --framework dotnet`. For Electron instead, see `./lait guide --goal search`. |

These records omit absolute paths, identifiers, compiler errors and machine inventory. Share only reviewed status fields. Invalid combinations (including `readiness --demo --inspect` or `readiness --json` without `--demo`) return usage on stderr and exit 2, not JSON. The separate `readiness --inspect` workflow below is **not** needed here.

### Continue to a .NET search starter

Replace the example with a new private folder outside the checkout on a fixed local drive with an existing parent. Preview `./lait new search --framework dotnet --destination 'C:\work\Guide'`. Review the [template](../templates/dotnet/README.md) and destination before approving creation. Run each step separately and stop on a nonzero `$LASTEXITCODE`:

```powershell
./lait new search --framework dotnet --destination 'C:\work\Guide' --apply
./lait validate --project 'C:\work\Guide'
```

If validation fails, preserve any edits and compare with a freshly generated copy. Review the generated files before building. Without the .NET SDK 9 or later, stop at validation and use the standalone demo. With those prerequisites and separate approval for each step:

```powershell
./lait build --project 'C:\work\Guide' --apply
./lait run --project 'C:\work\Guide' --run-local --smoke
```

Expect `search: printing`, `PASS: synthetic provider replies` and exit 0. This smoke test uses no inference service. Starter output can include local paths; keep it private. See [other starters](starters.md) for WinUI and Electron.

`./lait run --run-local` authorizes the checkout to run the starter. In contrast, `./run.ps1 -RunLocal` inside the generated project requests model inference. Search starters deliberately refuse that request with exit 2. For search use `./run.ps1` without the switch; results are original notices or a miss.

Each execution grant applies to one invocation. Without its grant, a change or run prints a **dry run**. Read-only checks execute immediately. A preview can reject invalid paths or project state; it does not establish runtime readiness. `./lait guide` asks for a goal and prints instructions only. Use `guide -Goal search` for noninteractive help. Other goals: `existing`, `install`, `winui`, `vision`, `chat`, `performance`, `release`.

## Toolkit commands

Use `--version` for the checkout version. Full long options such as `--host-name`, `--run-local` and `--inspect-markers` map to `-HostName`, `-RunLocal` and `-InspectMarkers`. Abbreviations and duplicates are rejected. `--help` shows common commands; `./lait help --all` shows the full reference. Start with `./lait setup` for a no-write checklist.

| Command after `./lait` | Scope |
|---|---|
| `new knowledge --framework winui --destination PATH` | [Preview a starter](starters.md). Only `--apply` creates files. |
| `add search --framework dotnet --project PATH` | Preview a sibling project to avoid inserting files into the existing app's build. `--apply` creates the sibling. |
| `plan search --project PATH --inspect-project` | Read one supported root manifest, identify framework and provider hints, then print the route and applicable change ID. |
| `add search --project PATH --integrate --plan` | Preview one of [ten in-project adapter types](integration.md). Use `--apply --expected-plan ID` in place of `--plan` after review. Include `--undo` in both invocations to move aside the unchanged adapter. |
| `new summarize` | Preview a [Foundry Local app](starters.md#generate-a-foundry-local-app) with summaries, chat and document answers. |
| `add summarize --project PATH --integrate --provider foundry --plan` | Preview adding one [working Foundry Local file](../src/FoundryAdapter/README.md) to a .NET app. Also for `chat` and `knowledge`. |
| `validate --project PATH` | Read the starter marker and compare expected inputs against this checkout. Extra files and runtime readiness are outside the check. |
| `build --project PATH --feed FEED --apply` | Build a trusted generated WinUI project. Omit `--feed` for .NET and Electron. |
| `run --project PATH --run-local --smoke` | Exercise a generated starter without inference. Omit `--smoke` to launch its default behavior. Review the destination and its build environment first. |
| `devices` | Preview redacted inventory; `--inspect` reads it. No execution trace or inference. |
| `explain --goal chat --provider Ollama` | Same fit and alternative explanation as `recommend`. |
| `models search --task chat`, `models info --model minilm`, `models recommend --task chat --memory 8GB`, `providers`, `compare --model qwen2.5-0.5b --other smollm2-135m` | Consult the [local catalog](catalog.md). No scans, remote lookup or acquisition. |
| `runtime list [--json]` | Show [catalog routes and evidence](catalog.md#which-runtime-should-i-check), not installed software. No probes or inference. |
| `models installed --inspect` | [List models already on this PC](#find-models-already-on-this-pc). Read-only. Omit `--inspect` for a preview. |
| `models use --id ID` | Show how to use one of those models in your app. Reads the same folders. Runs nothing. |
| `models use --id ID --destination PATH` | Preview [an app that uses the model](#create-an-app-for-a-model-you-have). Only `--apply` creates files. |
| `models status --directory ABSOLUTE_PATH [--json]` | Check the five named files immediately. No folder discovery, cache search, repair or execution. |
| `agents list`, `agents check --host-name VSCode` | Show [host routes](host-routes.md) and next steps without inspecting a host or project. For managed files, see [Manage one project skill](#manage-one-project-skill). |
| `export --destination PATH.json` | Preview creating a **blank** redacted report template. `--apply` creates a new file. No data collection, overwrite or upload. |
| `examples run explorer --run-local` | Launch the prebuilt [Local AI Explorer](../examples/local-ai-explorer/README.md). A successful launch confirms process creation only. Check the window and sample ferry lookup separately. Model requests require separate in-app action. |
| `examples run assistant`, `examples run studio`, `examples run meeting` | Preview a native example. Only add `--run-local` to launch after reviewing and building it. The assistant can reopen previously saved libraries. |

## Start with an existing project

```powershell
./lait guide -Goal existing
./lait init -Goal ocr -Provider LocalOCR -HostName Codex
./lait analyze -Project 'C:\work\sample'
./lait diagnose -Issue quality
```

For a new Windows desktop project, use `./lait guide -Goal winui`. To print a [target test plan](target-qualification.md), run `./lait qualify -Target winui` or choose `ocr`, `cpu`, `gpu`, `npu` or `foundry`. The plan is unverified until the approved checks have actually run. This command accepts no execution flags.

`init` prints an integration plan, not a scaffold. All options are optional. Choose a `recommend` goal below, name your current provider with that goal, and optionally select a host for a skill preview. Nothing is installed. For a receipt app, for example, first test recognition on synthetic receipts and keep manual correction available.

`analyze` previews the scope without accessing the path. `--inspect-markers` checks metadata for five known paths only. `--inspect-project` lists root names and reads one supported manifest to identify the stack. Use one scope at a time. `./lait plan search --project 'C:\work\sample' --inspect-project` adds a reviewable integration plan. See [apply and undo](integration.md) for the distinct `add search --integrate` route. It requires an explicit review step and never runs project scripts.

`--json` on `analyze`, `plan` and `add ... --integrate --plan` emits a `lait-preview-1` response with `command`, `capability`, `inspected`, `planId` and `messages` on success. On an inspection or planning failure (exit 1), read `error` and expect a null `planId`. Syntax errors (exit 2) still go to stderr. A null ID cannot authorize an edit. Keep the record private because it can include paths. Review the actual source and plan before giving the separate apply command. JSON is refused on writes.

For an eligible integration plan, read `change.operation` (`create` or `remove`), `change.manifestPath`, `change.manifestSha256`, `change.adapterPath`, `change.adapterSha256` and `change.backupPath` directly. The backup path is null on creation. `change.planId` matches the top-level ID. Advice without an edit has no change object. Do not parse display messages or turn a successful preview into an automatic write.

`diagnose` suggests the next check without running it. Select `setup` (default), `assets`, `quality`, `speed` or `skill` with `-Issue`. For example, separate a retrieval miss from an incorrect generated answer before changing models.

## Match a model to a task

```powershell
./lait models compatibility -Model compact -Goal search
./lait models compatibility -Model Medium -Goal knowledge
```

This compares **example roles**, not installed files or hardware. `vision` is for fixed labels; `search` and `compact` are retrieval packs. `Small`, `Medium` and `Hybrid` are Qwen generation choices for `chat`. The `knowledge` runner needs both `search` (FP32) and one Qwen choice; Compact is not interchangeable there. A partial fit or unsupported pairing is still a completed advisory lookup (exit 0), not a readiness signal. Verify assets separately below.

## Choose a route and check prerequisites

```powershell
./lait recommend
./lait recommend -Goal knowledge
./lait recommend -Goal chat -Provider Ollama
./lait readiness
./lait report
```

`recommend` prompts for a goal. Press Enter to exit or supply `-Goal chat|search|knowledge|vision|ocr|speech|onnx` to skip the prompt. Use `-Provider` for a requested or existing implementation. This short name is echoed as the starting point; the CLI never invokes it. Check the exact task, model, license and deployment constraints before changing providers.

`readiness` prints a checklist. **Only after approving both checks**, run `./lait readiness -Inspect`. This runs [Windows inventory](../plugins/local-ai-toolkit/skills/local-ai-toolkit/scripts/inspect-windows.ps1) and the [SDK binding check](maintainers/binding-checks.md). It prints machine hints, reads local SDK and package caches and compiles guide fragments in temporary storage. Missing prerequisites can return 2. Model availability, actual acceleration and application readiness still require separate tests. Neither command starts inference.

`report` prints instructions for a manual summary. It reads no previous output and writes no report file. Share only reviewed aggregate results; omit prompts, documents, paths, identifiers and raw logs.

## Manage one project skill

Use an existing local Windows project. To preview a VS Code install, replace the sample path and run:

```powershell
./lait agents check --host-name VSCode
./lait agents install --project 'C:\work\sample' --host-name VSCode
```

**VSCode, VisualStudio and Copilot share one managed copy** under `.github/skills/` and one history per project and skill. Install once. Updating, rolling back or uninstalling through any of these names affects all three. Other managed hosts are `OpenCode`, `Claude` and `Codex`. For Cursor, Windsurf or Gemini, use `agents check --host-name NAME` to review the manual route. Confirm support and the folder location before copying a complete skill folder. Don't mix manual and managed copies.

Review the preview, then append `--apply --expected-plan ID` to that command, replacing `ID` with the exact `Plan ID:` value. VSCode and VisualStudio resolve to the same Copilot destination and history, so they share a plan for the same change. After installation, run `./lait agents verify --project 'C:\work\sample' --host-name VSCode`. Use `agents update`, `agents rollback` or `agents uninstall` with the same project and host to preview later changes. `--skill` defaults to `local-ai-toolkit`; use the same exact skill ID throughout.

For all four managed changes, `--apply` alone still works but does not check a prior preview. If the plan is stale, nothing is written. Omit both `--apply` and `--expected-plan ID`, review the new preview and use its ID only if you approve. Do not pass `--expected-plan` to a preview or verification command.

The direct commands still work. `agents verify` is `doctor`; the other four actions keep their names. **Bare `doctor` returns usage (exit 2)** because it needs a project and host. For environment checks, `./lait readiness` previews what `--inspect` would run. For demo source metadata only, use `./lait readiness --demo`.

```powershell
./lait install -Project 'C:\work\sample' -HostName Codex
./lait doctor -Project 'C:\work\sample' -HostName Codex
./lait update -Project 'C:\work\sample' -HostName Codex
./lait rollback -Project 'C:\work\sample' -HostName Codex
./lait uninstall -Project 'C:\work\sample' -HostName Codex
```

Review paths, hashes and changes. Append **`-Apply`** only to the specific change you approve. `doctor` checks a managed copy against the checkout and rejects `-Apply`. It fails before the first installation. Rollback can remove a first installation or restore an older copy. Uninstall retains project history. See [project manager](project-manager.md) for backups, recovery and host discovery limits.

## Find models already on this PC

Prefer a window? [Local AI Explorer](../examples/local-ai-explorer/README.md#find-the-models-on-this-pc) has the same list on its **My models** page.

```powershell
./lait models installed --inspect
./lait models installed --inspect --duplicates
./lait models use --id "ollama:qwen3:1.7b"
```

The list covers the usual folders of Foundry Local, LM Studio, Ollama and Hugging Face, which llama.cpp also uses. Apps built with the Foundry Local SDK each keep their own models, so it also looks in `.APPNAME\cache\models` in your user folder. If a Foundry Local model is in two of these folders, the IDs end in `@1` and `@2`. It follows `OLLAMA_MODELS`, `HF_HOME`, `HF_HUB_CACHE`, `HUGGINGFACE_HUB_CACHE` and `LLAMA_CACHE`. If you moved the Foundry Local or LM Studio folder, or keep models elsewhere, add `--directory` with its full path. That reads the one folder instead. Foundry Local models in it keep their names.

- **Nothing is changed, downloaded or run.** The command reads names, sizes, small settings files and the start of GGUF files. It skips network drives, online-only files and links that leave the folder.
- **"Should run" is not a test.** It means the model is saved by an app that runs that kind of file. Memory, speed and support for a very new model are not checked.
- **`--duplicates` reads whole files** when their sizes match, so it can take minutes. Ctrl+C stops it. Names that share the same data count once. Remove extra copies in the app they belong to.
- **Folder paths are hidden** unless you add `--show-paths`. Model names are always shown, so check the output before sharing it.

### Create an app for a model you have

```powershell
$app = "$HOME\MyApp"   # a new folder inside one that exists
./lait models use --id ollama:qwen3:1.7b --destination $app          # shows what it would do
./lait models use --id ollama:qwen3:1.7b --destination $app --apply  # creates it
```

| The model is in | You get | Before `./run.ps1 check` |
|---|---|---|
| Ollama or LM Studio | [A small .NET app](../templates/server/README.md) with no packages | Start Ollama, or the server on LM Studio's Developer page |
| Foundry Local | [The Foundry Local app](../templates/foundry/README.md) | Run `./build.ps1`, which downloads about 270 MB of packages |

- `model.json` in the new folder names the model, so the app needs no options. For Foundry Local it also has the model's folder. The model is not copied or run.
- LM Studio's files do not say which name its server uses. The app matches the file name to the list LM Studio offers. If it is not sure, it shows the list and stops.
- **Search, ranking and speech models get no app.** The command recognizes them by name and kind, so it can be wrong. GGUF and ONNX files outside those apps get advice only.

### Add the code to your own app

For Ollama and LM Studio models, `models use` without `--destination` points to one file to copy: [LocalServer.cs](../src/LocalServer/LocalServer.cs) for .NET 8 or later, or [local-server.mjs](../src/LocalServer/local-server.mjs) for Node.js. Both contact only this PC, stop after 10 minutes unless you set another limit, and refuse replies over 4 MB. The app that answers could still pass a request to an online model, so check its settings before sending private text. On 31 December 2026 the code listed models, answered, stopped when cancelled and refused unknown names with Ollama 0.40.26 and LM Studio's background app 0.1.6, using one 28B model on a CPU. Finding saved models worked with both too. The LM Studio desktop app and a GPU were not tested.

## Verify staged assets and preview examples

`models list` describes reviewed pins without looking for installed files. To check **one graph**, supply its `model` value from `models list --json` and the absolute path to an approved local file. Use a stable private folder outside the checkout on a fixed local drive. Avoid links (including hard links and junctions), cloud placeholders, aliases and network shares. Do not change the file or its parent folders during verification.

```powershell
./lait models list --json
./lait models verify --model minilm --path 'C:\fixtures\models\minilm.onnx' --json
./lait models verify --model compact --path 'C:\fixtures\models\minilm-avx2.onnx' --json
./lait models verify --model mobilenetv2 --path 'C:\fixtures\models\mobilenetv2-12.onnx'
```

Both forms accept `--json` for one `lait-models-1` object without local paths. Read `status`, `verified` and `next` alongside the exit code. Listing returns `not_checked` (0); `assets[].model` is null for pack-only files. Only `verified` (0) means the selected graph matches the reviewed length and SHA-256. Runtime `readiness` stays `unknown`. Nothing is installed, fetched, repaired or run.

- `unsupported_model` (2): use `minilm` (FP32), `compact` (AVX2 export) or `mobilenetv2`. Missing arguments or extra grants are usage errors (2, plain stderr).
- `unsafe_path` or `unavailable` (1): check the absolute path, file type, local availability and read permission. Do not bypass access controls.
- `size_mismatch` or `digest_mismatch` (1): stop. Confirm the export and restore an approved copy of that revision before retrying. For `manifest_error` (1), restore the trusted checkout, not just a replacement hash.

To check **all three packs at once**, authorize reads by supplying a stable private folder as above. Use fully local files and keep the directory tree unchanged during verification. No separate execution grant is accepted.

```powershell
./lait models status --directory 'C:\fixtures\models'
./lait models status --directory 'C:\fixtures\models' --json
```

`lait-status-1` reports `files[]` by manifest name, expected `bytes`, `status` and boolean `verified`. `packs[]` lists required filenames, `gaps`, `verified` and runner prerequisites (`requires`). Vision needs the graph and labels. Search and Compact each need their own graph and the same `vocab.txt`. Compact also needs AVX2, **not checked**. `storageBytes` sums unique expected files, `verifiedBytes` counts matching files once. Neither measures disk usage. Outputs omit the supplied path.

- `verified` (0): every pin matched length and SHA-256. Runtime `readiness` remains `unknown`; review terms and prerequisites separately.
- `incomplete` (1): use `packs[].gaps` to identify affected packs. For `missing` or `unavailable`, check the exact names, permissions and locks. For `unsafe_path`, use an unlinked, fully local copy. For `size_mismatch` or `digest_mismatch`, do not run the file; compare `models list --json` and restore an approved revision. Repeat status.
- `unsafe_path` or `manifest_error` (1) at the top level: no inventory. Choose an existing safe folder or restore the trusted checkout respectively. Invalid options or an omitted directory give usage (2), not JSON.

**Runtime catalog errors:** If `runtime list --json` cannot read a complete catalog, expect exit 1, `status: catalog_error` and an empty `routes` list. Restore the catalog and scripts together before retrying. This is different from discovering that a runtime is missing: this command does not query the machine.

For **complete packs** checked separately, choose `vision`, `search`, `compact` or `all`. Use a trusted, unlinked directory outside the checkout. These existing text commands check the required filenames, lengths and SHA-256 digests and can display the directory. Verification does not certify licenses or runtime compatibility.

```powershell
./lait models verify vision -Directory 'C:\fixtures\models'
./lait models verify search -Directory 'C:\fixtures\models'
./lait examples run vision -Directory 'C:\fixtures\models'
./lait examples run search -Directory 'C:\fixtures\models'
```

Append **`-RunLocal`** to one `examples run` command to authorize temporary copies, compilation and local inference. Vision classifies generated drawings. Search uses the FP32 Retrieval task to rank fictional articles. Both require Windows x64 and the [pretrained runner's cached prerequisites](../examples/pretrained/README.md). Missing assets or runtime components stop execution. `compact` is a `models verify` selection; for Compact inference choose `examples run documents -Model Compact` or `benchmark local`.

## Larger local examples

All three workflows require Windows x64, the pinned .NET SDK 11.0.101, .NET 11.0.1 and [cached runtime DLLs](../examples/ort-runtime.ps1), including the lexical document evaluation. Compact and `benchmark local` also require AVX2. Only the explicit grants below enable these workloads.

```powershell
./lait examples run documents -Model Compact
./lait examples run qwen -Model Medium
./lait benchmark local -Directory 'C:\fixtures\models'
```

These commands preview by default. Append `-RunLocal` only for the selected approved workload. [Document search](../examples/document-search/README.md) accepts `Lexical`, `FP32` or `Compact` and evaluates a synthetic corpus using a temporary store. Neural modes expect the existing pack at the documented temporary path. [Qwen](../examples/cached-qwen/README.md) accepts `Small`, `Medium` or `Hybrid` and uses the matching cached files for three fixed synthetic requests. A failed exact-copy check returns 1, even when both other generations complete. The [local benchmark](../examples/inference-bench/README.md) runs eight fresh CPU workers sequentially using both MiniLM exports. It is separate from the synthetic benchmark below.

## Knowledge and evaluation

To try the native [WinUI 3 Office guide](../examples/winui-local-ai/README.md), preview `./lait examples run winui`. After building it yourself in the trusted Windows x64 checkout, add `-RunLocal` to open the window. This grants launch only. The command uses the fixed Release output, has no custom path option and does not build or install anything. Exit 0 on launch indicates the process started. Use the separate smoke checks to verify interaction and optional MiniLM ranking.

Preview each workload separately:

```powershell
./lait examples run knowledge
./lait evaluate retrieval
./lait evaluate generation
```

Use **`-RunLocal`** only for an approved workload. The commands below permit local execution, including temporary compilation and use of cached assets. Review the indicated runner first. If prerequisites are missing, stop and review the requirements; these commands do not fetch missing files.

| Approved command after `./lait` | Runner and scope |
| --- | --- |
| `examples run knowledge -Model Medium -RunLocal` | `examples/knowledge/run.ps1 -Model Medium -RunLocal` retrieves evidence and generates an answer. `Medium` is the default; `Small` and `Hybrid` select other cache entries. |
| `evaluate retrieval -RunLocal` | [Retrieval quality](../examples/retrieval-quality/README.md) runs both exports. Exit 0 means the experiment completed. Read the separate qualification results. |
| `evaluate summarize --project PATH --model ID --run-local` | Summarizes [20 tricky notes](../examples/foundry-local-starter/README.md#test-a-model-on-20-tricky-notes) with an app the toolkit created and reports checks, time and memory. The output has totals and note numbers only. `--show-text` adds file names, notes and summaries, also to a saved report. Add `--other ID` to compare, `--notes PATH` for your own, `--cache DIR` for another model folder, `--hardware NAME` for GPU or NPU models and `--destination NEW.json` to save. Exit 0 means it ran, not that the summaries are right. |
| `evaluate generation -RunLocal` | [Generation quality](../examples/generation-quality/README.md) runs eight fixed questions on Medium. Select another cache with `-Model Small` or `-Model Hybrid`. Quality failures return 1. The separate `examples/cached-qwen/test.ps1 -RunLocal` regression checks previously observed outcomes, including a known Small miss. |

## Benchmark, test and package

```powershell
./lait benchmark
./lait test
./lait package -Destination 'C:\builds\new-release'
```

| Append to the matching command | Effect |
| --- | --- |
| `-RunBenchmark` | Writes temporary JSON and runs the [performance lab](../examples/performance-lab/README.md) on invented observations. The `synthetic-only` result makes no hardware performance claim. |
| `-RunTests` (`./lait test --run-tests`) | Runs [test-all.ps1](../tools/test-all.ps1) with `-SkipExamples`: temporary fixtures, SDK contract checks and packaging checks. Requires Git and committed package inputs. Skips the SDK execution suite (`src/test.ps1`), generated project and integration builds, feature and media adapter builds, compiled CLI parity and Node and .NET examples. A pass does not qualify those paths. |
| `-WritePackages` | Runs [package-all.ps1](../tools/package-all.ps1) from committed Git inputs. Creates parent directories, temporary build files, archives and `SHA256SUMS`. Choose a new local directory outside the checkout without links. Nothing is published. |

## Automation

Inspect `$LASTEXITCODE` immediately after each command. `0` means the requested operation or preview succeeded. `1` indicates a failure such as a missing asset, digest mismatch or failed check. `2` means `USAGE:` (invalid syntax or unsupported options) or a blocked runner (`BLOCKED:` or a blocked benchmark gate). Explicit child exit codes propagate. A successful preview grants no permission to a later invocation.

Run `pwsh -NoProfile -NonInteractive -File ./tools/test-cli.ps1` for isolated CLI checks. These use temporary fixtures and stand-ins for grants that would modify projects, run models, build packages or recursively invoke the suite.
