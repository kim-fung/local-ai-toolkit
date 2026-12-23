# Two synthetic notes, one model load

**Experiment.** See [all examples](../README.md).

**Runs on CPU with a real model; the small model used gets facts wrong. See the [observed run](#observed-run-22-december-2026).** See the [optional offline build checks](../../docs/foundry-build.md) for the package list and limits. `Program.cs` pins `Microsoft.AI.Foundry.Local` to 2.5.0 and uses the in-process SDK. It requests only the local catalog and does not explicitly start a server, install software, download models or providers, or use cloud inference. This is not a network isolation guarantee. Only `garden` (default) and `orbit` are accepted as note names, not note text or paths.

For strict offline qualification, **do not run Notes or register a model**. Use the [read-only isolation check](../../docs/foundry-build.md#strict-offline-qualification) instead. It reports why manager startup is blocked, even with an intact feed.

Under the separate manual acceptance procedure, `Notes --both` summarizes `garden` then `orbit` in one process. Each note gets a fresh chat session, prompt and output buffer. The app prints both labeled summaries together after cleanup. A blank, interrupted or incomplete response stops the batch and discards both drafts. Registration stays a separate command.

Batch output has two lines, starting with `garden:` and `orbit:` respectively. The app replaces embedded line breaks with spaces, so generated labels stay within the summary text. Single-note runs print the unlabeled summary with embedded line breaks intact.

## Observed run, 22 December 2026

One connected run on a Windows x64 virtual machine (AMD EPYC, no NPU, build 26300) with the cached `qwen2.5-0.5b-instruct-generic-cpu-4` v4 model, matching the [cached Qwen pins](../cached-qwen/pins.psd1), copied into the staging folder. The network was **not** blocked, so this is not the manual acceptance below and says nothing about disconnected operation or telemetry.

Registration and every summary exited 0; each summary run took about 5 to 6 seconds. **The summaries failed the fact checks.** For `garden`, the model wrote that roses were rejected "as the delivery date was open", a reason the note does not give. For `orbit`, it treated June 8 as the postponement date, added technical concerns the note does not mention and dropped that June 8 is only proposed. `--both` repeated both errors. Treat this as proof the SDK path runs, not as usable output.

### Larger models, same setup and prompt

| Cached model | Result | Time per run |
|---|---|---|
| `qwen3-1.7b-generic-cpu-2` v2 | No summary: every run ended "Incomplete summary" (exit 4) | 16 to 19 s |
| `qwen3.5-2b-text-generic-cpu-1` v1 | Both notes correct, alone and with `--both` (exit 0) | 12 to 14 s |

The 2B model wrote "Mira chose tulips for April, and the team rejected roses, while the delivery date remains open." and "Mina postponed the satellite test, with June 8 proposed but not confirmed." That is two short notes on one machine, not a quality benchmark. The cause of the 1.7B failure was not investigated.

## Offline check (.NET 11, from repository root)

```powershell
dotnet run --project examples/foundry-local-notes/tests
```

The dependency-free executable compiles `Workflow.cs` with an in-memory fake. With existing Release build inputs, use `dotnet run --project examples/foundry-local-notes/tests -c Release --no-restore`. Fresh fake instances share only simulated catalog and asset state. Tests cover missing or stale confirmation, interrupted registration, external repair, cancellation at each operation, load/stream/unload faults, delayed completion, blank or truncated output and independent prompts. These checks cannot establish native compatibility, persistent registration, quality, placement or disconnected operation.

The batch tests hold the first terminal result and unload open separately, compare both prompts with single-note runs and inject faults, cancellation and an expired cleanup budget. The fake checks request order and output suppression. Native session isolation still needs manual acceptance.

`Workflow` attempts one unload after each successful load, including when cancellation arrives during load. `NativeModel.OpenSession` creates a `NativeSession` for each note. It checks fit before each turn, disposes streamed items and accepts only a terminal `Stop`. The workflow checks that the session started empty and advanced one turn per answer, then disposes it before the next note or unload. A failed load leaves cleanup to manager disposal.

The internal `structuredReview: true` path exercises a second turn in the **same** session for that note. Only the follow-up instruction is sent; the SDK retains the first exchange. The fake tests opt in; there is no CLI flag or change to the startup gate. `NoteReview.Parse` accepts only a JSON object with one `decision` and one `openQuestion` string (nonblank, at most 512 UTF-16 units each after trimming, no internal control characters). The app validates the shape, not the facts. This is not SDK-enforced constrained decoding. Invalid output, missing history advancement, cancellation or disposal failure rejects the batch without a fallback request.

The two-minute cooperative deadline covers the whole run. Unload uses an independent ten-second cancellation token even after Ctrl+C. An expired cleanup budget suppresses all output drafts (exit 4, or 130 for caller cancellation). This is **not a hard process timeout**: the [v2.5.0 model](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Detail/Model.cs) passes the [IModel](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/IModel.cs) token to a [task wrapper](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Utils.cs). Cancellation can prevent scheduling but cannot interrupt a running native unload. The app awaits it before disposing the manager. Session and manager disposal can also overrun. Wait for exit before retrying.

## Manual acceptance only — separate approval required

1. Use an isolated, disconnected test machine with outbound traffic blocked. Have the owner verify the SDK, native dependencies, CPU provider and .NET 11 toolchain are already available. Build only with approved, already restored dependencies. If anything is missing, stop; these commands do not prepare the environment.

   ```powershell
   cd examples/foundry-local-notes
   dotnet build Notes.csproj --no-restore
   $app = '.\bin\Debug\net11.0\win-x64\Notes.exe'
   & $app garden
   ```

2. With no assets expect exit 3 and no draft. For setup require a licensed, administrator-verified CPU ONNX Runtime GenAI chat model (4096 context, weights, tokenizer, template and `genai_config.json`) already staged read-only at `C:\ProgramData\FoundryNotes\cpu-v1`. Verify digests, permissions and directory identity externally. With only the staging marker and no operator confirmation, expect exit 3 before catalog access, even with registration approval.

   Only after verifying all prerequisites, set `$env:FOUNDRY_NOTES_VERIFIED = 'notes-generic-cpu:1'` in a dedicated temporary PowerShell session. This records the operator's assertion for child processes. Anyone launching the app can supply it; the app cannot independently establish integrity or detect stale confirmation for the same ID. Close the shell after testing or whenever conditions change. Reverify before setting it again. Every launch requires the exact variant and staging marker. Inference also requires local registration, matching ID, cache and path.
3. Only with consent to write the current user's local SDK catalog entry `notes-generic-cpu:1`, run `& $app --approve-registration`. Setup does not run inference. Try Ctrl+C during setup in a disposable profile. If cancellation takes effect, expect exit 130, not a success message. Wait for exit before restarting under the same account. Cancellation does not guarantee rollback.
   - No entry: ordinary startup declines. Only an approved retry may register it.
   - Entry exists but assets are unusable: expect exit 3 on a failed staging, cache or path check, both on restart and on approved retry. Neither should register again or generate a draft. Have the owner repair the assets externally. Never delete a shared cache.
   - Entry and assets pass checks: an approved retry validates the existing entry without another write. Ordinary startup checks again before inference.
4. Restart disconnected. Run `& $app garden` then `& $app orbit`. Expect one draft each. For `garden`, Mira chose tulips for April. **The team rejected roses.** The delivery date is open. For `orbit`, Mina postponed the satellite test; June 8 is proposed, not confirmed. Reject mixed names, misattributed decisions, invented commitments or duplicate output.
5. Run `& $app --both`. Check the same facts separately under `garden:` and `orbit:` in that order. No earlier note or answer should appear in the second summary.
6. Cancel during generation, including during the second request (Ctrl+C or two-minute cooperative deadline): expect exit 130 without either draft, then retry in a fresh process. Missing runtime, failed load or incomplete output must not produce a summary.

Keep only approved versions, stage, exit code, fact checks and observed network behavior. No private notes, transcripts, paths, raw logs or prompts in evidence. The null logger and disabled nonessential telemetry do not prove silence; verify traffic and local traces independently. Treat attempted acquisition or dependence on online refresh as failed acceptance.

Sources: [v2.5.0 C# local registration](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/README.md), [catalog](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Catalog.cs), [session](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Session.cs), [Learn overview](https://learn.microsoft.com/azure/foundry-local/how-to/how-to-use-native-chat-completions) and [local lifecycle guide](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/references/foundry-local.md). Use tagged API contracts rather than copying the walkthrough's downloads.
