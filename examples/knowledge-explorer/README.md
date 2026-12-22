# Knowledge explorer

Windows desktop example for checking search results against their sources. Use a trusted checkout, local fixed storage and synthetic text. No model is required for the default search. From the repository root in PowerShell, with the .NET 11 SDK and Windows Desktop targeting pack already installed:

```powershell
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
dotnet build examples/knowledge-explorer -c Release
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll
```

1. Choose **Import files**. Pick readable UTF-8 `.txt` or `.md` files (up to 256 KiB each, 16 per base). Linked or offline paths are rejected. Reimport a path to refresh its snapshot. A failed import leaves the last successful snapshot intact.
2. Enter words and press Enter. The default ranking counts distinct case-insensitive substring matches, breaking ties by import and passage order. Each nonblank line is split into passages of up to 220 UTF-16 units; terms spanning a boundary may not match. Split collections above 20,000 passages into smaller bases.
3. Select a passage to highlight it in the full snapshot. Check its line number and path (hover for the full path). No generated answers, rendered Markdown or executable links. **Clear** clears the query and results, not the files.
4. **New knowledge base** starts an independent collection. Switch between up to eight collections with the dropdown. **Remove source** revokes the selected snapshot from this base and clears results. It does not delete the original or copies imported elsewhere. External changes or deletions do not revoke a snapshot automatically.

## Optional local MiniLM

Check **Use local MiniLM** before searching to compare the query with **all passages in the current base**. Each search sends those strings to a local child process via stdin, not command arguments. The app waits for this operation before allowing edits. The worker uses the checkout's [runtime launcher](../ort-runtime.ps1), [asset checks](../pretrained/assets.ps1) and [encoder](../pretrained/Retrieval.cs). It checks and copies the pre-staged `minilm.onnx` and `vocab.txt` from `$env:TEMP/windows-local-ai/models` into a unique temporary build folder. See [asset terms](../pretrained/assets.json). Normal exit removes the folder; forced termination may leave runtime/model files. No acquisition, provider download or remote fallback.

Requires Windows x64, standard PowerShell 7 location, SDK 11.0.101, .NET 11.0.1 and the launcher's pinned cached DLLs. Uses ORT 1.28.3 CPU with telemetry disabled. The worker compiler may report the shared example's CS1701 assembly version warning. Use the standard Release output location inside this checkout.

The worker returns at most ten passages with cosine similarity ≥ 0.30. This heuristic is not a confidence score. Missing assets, worker errors, timeout (45 seconds), more than 128 passages or text outside the encoder's narrow English subset (including many Markdown characters) switch the entire search to explicitly labeled keyword fallback. An empty successful semantic result is not a fallback; uncheck the option to retry with keywords.

## Synthetic checks

```powershell
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll --smoke
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll --smoke --semantic
```

The second command additionally requires actual MiniLM ranking. Both open WPF windows, exercise controls and the import handler with temporary synthetic files, then exit. The lifecycle checks use PowerShell 7 without model assets: one closes a window during a delayed search and checks for surviving processes and late results. Another lets the parent exit with a child holding the output pipes and verifies deadline fallback. To test the smoke harness itself, append `--close-early` to the first command: expect exit **1**, not success, and no `smoke.png`.

The semantic worker waits for a start byte before launching descendants. The app sends that byte only after attaching a private Windows kill-on-close job. Closing the window cancels the search without waiting for process exit on the dispatcher. A single deadline covers startup, stdin, process exit and both output drains (16,384 characters each). Environments that disallow job assignment use keyword fallback. Windows process termination is asynchronous; forced stops can leave temporary model copies as noted above.
