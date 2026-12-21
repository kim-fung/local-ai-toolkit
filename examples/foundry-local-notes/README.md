# Two synthetic notes, one local summary per process

**Native binding unverified.** `Program.cs` targets Windows x64 and pins `Microsoft.AI.Foundry.Local` to 2.5.0. It uses the in-process SDK, not a server. There is no public catalog, installer, model or provider download, cloud fallback, note input or path argument. Only `garden` (default) and `orbit` are accepted as note names.

## Offline check (.NET 11, from repository root)

```powershell
dotnet run --project examples/foundry-local-notes/tests
```

The dependency-free executable compiles `Workflow.cs` with an in-memory fake, not the native project. It checks missing assets, consent, interrupted registration, explicit recovery, restart, cancellation, truncation and independent prompts. This does **not** establish SDK compatibility, persistent registration, quality, placement or offline behavior.

## Manual acceptance only — separate approval required

   ```powershell
   cd examples/foundry-local-notes
   dotnet build Notes.csproj --no-restore
   $app = '.\bin\Debug\net11.0\win-x64\Notes.exe'
   & $app garden
   ```

2. With no assets expect exit 3 and no draft. For setup require a licensed, administrator-verified CPU ONNX Runtime GenAI chat model (4096 context, weights, tokenizer, template and `genai_config.json`) already staged read-only at `C:\ProgramData\FoundryNotes\cpu-v1`. Verify digests, permissions and directory identity externally. The app checks a marker, ID, cache and path, **not** integrity. With files but no registration, ordinary startup must still decline.
3. Only with consent to write the current user's local SDK catalog entry `notes-generic-cpu:1`, run `& $app --approve-registration`. No inference during setup. Try Ctrl+C during setup in a disposable profile. Registration may finish before cancellation takes effect; wait for exit, recheck state and retry setup explicitly if needed. Never delete a shared cache.
4. Restart disconnected under the same account. Run `& $app garden` then `& $app orbit`. Expect one draft each: Mira chose tulips, rejected roses and has no delivery date; Mina's satellite test was postponed and June 8 is tentative. Reject mixed names, invented commitments or duplicate output. Cancel during generation (Ctrl+C or two-minute cooperative deadline): expect exit 130 without a draft, then retry in a fresh process. Missing runtime, failed load or incomplete output must not produce a summary.

Keep only approved versions, stage, exit code, fact checks and observed network behavior. No private notes, transcripts, paths, raw logs or prompts in evidence. The null logger and disabled nonessential telemetry do not prove silence; verify traffic and local traces independently. Treat attempted acquisition or dependence on online refresh as failed acceptance.

Sources: [v2.5.0 C# local registration](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/README.md), [catalog](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Catalog.cs), [session](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/cs/src/Session.cs), [Learn overview](https://learn.microsoft.com/azure/foundry-local/how-to/how-to-use-native-chat-completions) and [local lifecycle guide](../../plugins/windows-local-ai/skills/windows-local-ai/references/foundry-local.md). Use tagged API contracts rather than copying the walkthrough's downloads.
