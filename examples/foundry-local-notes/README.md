# Two synthetic notes, one local summary per process

**Native binding unverified.** `Program.cs` targets Windows x64 and pins `Microsoft.AI.Foundry.Local` to 2.5.0. It uses the in-process SDK, not a server. There is no public catalog, installer, model or provider download, cloud fallback, note input or path argument. Only `garden` (default) and `orbit` are accepted as note names.

## Offline check (.NET 11, from repository root)

```powershell
dotnet run --project examples/foundry-local-notes/tests
```

The dependency-free executable compiles `Workflow.cs` with an in-memory fake. With existing Release build inputs, use `dotnet run --project examples/foundry-local-notes/tests -c Release --no-restore`. Fresh fake instances share only simulated catalog and asset state. Tests cover missing or stale confirmation, interrupted registration, external repair, cancellation at each operation, load/stream/unload faults, delayed completion, blank or truncated output and independent prompts. These checks cannot establish native compatibility, persistent registration, quality, placement or disconnected operation.

`Workflow` pairs each successful load with one unload, including when cancellation arrives during load. It buffers ordered text privately until generation and cleanup succeed. `NativeModel` owns one new session per generation, checks request fit, disposes streamed items and accepts only a terminal `Stop`. A failed load leaves cleanup to the adapter's manager disposal. Cancellation is cooperative; wait for cleanup before retrying.

## Manual acceptance only — separate approval required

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
   - Entry and assets pass checks: an approved retry validates the existing entry without another write. Ordinary startup checks again before inference.
4. Restart disconnected. Run `& $app garden` then `& $app orbit`. Expect one draft each. For `garden`, Mira chose tulips for April. **The team rejected roses.** The delivery date is open. For `orbit`, Mina postponed the satellite test; June 8 is proposed, not confirmed. Reject mixed names, misattributed decisions, invented commitments or duplicate output.
5. Cancel during generation (Ctrl+C or two-minute cooperative deadline): expect exit 130 without a draft, then retry in a fresh process. Missing runtime, failed load or incomplete output must not produce a summary.

Keep only approved versions, stage, exit code, fact checks and observed network behavior. No private notes, transcripts, paths, raw logs or prompts in evidence. The null logger and disabled nonessential telemetry do not prove silence; verify traffic and local traces independently. Treat attempted acquisition or dependence on online refresh as failed acceptance.

Sources: [v2.5.0 C# local registration](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/README.md), [catalog](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Catalog.cs), [session](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Session.cs), [Learn overview](https://learn.microsoft.com/azure/foundry-local/how-to/how-to-use-native-chat-completions) and [local lifecycle guide](../../plugins/windows-local-ai/skills/windows-local-ai/references/foundry-local.md). Use tagged API contracts rather than copying the walkthrough's downloads.
