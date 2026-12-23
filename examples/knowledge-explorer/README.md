# Knowledge explorer

**Experiment.** See [all examples](../README.md).

Windows desktop example for checking search results against their sources. Use a trusted checkout, local fixed storage and synthetic text. No model is required for the default search. From the repository root in PowerShell, with the .NET 11 SDK and Windows Desktop targeting pack already installed:

```powershell
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
dotnet build examples/knowledge-explorer -c Release
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll
```

1. Choose **Import files**. Pick readable UTF-8 `.txt` or `.md` files (up to 256 KiB each, 16 per base). Linked or offline paths are rejected. Reimport a path to refresh its snapshot. A failed import leaves the last successful snapshot intact.
2. Enter words and press Enter. The default ranking counts distinct case-insensitive substring matches, breaking ties by import and passage order. Each nonblank line is split into passages of up to 220 UTF-16 units; terms spanning a boundary may not match. Split collections above 20,000 passages into smaller bases.
3. Select a passage to highlight it in the full snapshot. Check its line number and path (hover for the full path). Search alone never generates answers. There is no rendered Markdown or executable link. **Clear** clears the query and results, not the files.
4. **New knowledge base** starts an independent collection. Switch between up to eight collections with the dropdown. **Remove source** revokes the selected snapshot from this base and clears results. It does not delete the original or copies imported elsewhere. External changes or deletions do not revoke a snapshot automatically.

Collections live in memory for one window only. There is no persistent document index, secure memory erasure, protection against concurrent local filesystem tampering or control over Windows paging, clipboard or shell history. Use only trusted folders and a private session.

## Optional local MiniLM

Check **Use local MiniLM** before searching to compare the query with **all passages in the current base**. Each search sends those strings to a local child process via stdin, not command arguments. The app waits for this operation before allowing edits. The worker uses the checkout's [runtime launcher](../ort-runtime.ps1), [asset checks](../pretrained/assets.ps1) and [encoder](../pretrained/Retrieval.cs). It checks and copies the pre-staged `minilm.onnx` and `vocab.txt` from `$env:TEMP/local-ai-toolkit/models` into a unique temporary build folder. See [asset terms](../pretrained/assets.json). Normal exit removes the folder; forced termination may leave runtime/model files. No acquisition, provider download or remote fallback.

Requires Windows x64, standard PowerShell 7 location, SDK 11.0.101, .NET 11.0.1 and the launcher's pinned cached DLLs. Uses ORT 1.28.3 CPU with telemetry disabled. The worker compiler may report the shared example's CS1701 assembly version warning. Use the standard Release output location inside this checkout.

The worker returns at most ten passages with cosine similarity ≥ 0.30. This heuristic is not a confidence score. Missing assets, worker errors, timeout (45 seconds), more than 128 passages or text outside the encoder's narrow English subset (including many Markdown characters) switch the entire search to explicitly labeled keyword fallback. An empty successful semantic result is not a fallback; uncheck the option to retry with keywords.

## Optional extractive answers

Import a synthetic text file containing `The garden workshop is in Maple Hall.` on its own line. Search for `Where is the garden workshop?` with keywords or MiniLM. Select that passage and choose **Ask local Qwen**. Each click authorizes one local request with only the question and selected passage via stdin. **Cancel answer** stops it. Changing the query, selection, search mode, sources or base clears the answer and cancels any pending request. Closing the window also stops the worker.

The accepted forms are deliberately narrow:

- `Where is X?` requires `X is in Maple Hall.` (one alphabetic name before `Hall`) or `X is in Room 12.` (room number 1–9999, no leading zeros).
- `When does X start?` requires `X starts at noon.`, `X starts at midnight.` or a 24-hour time such as `X starts at 09:30.`

Use simple English letters, digits, spaces and hyphens for X. The selected statement must occupy a single complete line and fit one passage. Other shapes, including dates and alternatives, abstain before inference. The host checks the question form, subject, current snapshot identity and span again before publication. Only an exact whole-line match after decoder trimming is displayed. The host adds filename, line and zero-based half-open UTF-16 offsets in the LF-normalized snapshot. This checks quotation, not truth or conflicts between sources. Inspect the highlighted source. Failures leave search available; there is no substitute answer.

Requires the same local runtime as MiniLM but not the MiniLM assets. Uses the [Medium pin](../cached-qwen/pins.psd1) (Qwen3 1.7B v2), [tokenizer](../cached-qwen/Tokenizer.cs) and [decoder](../cached-qwen/Generate.cs) directly. See [cached prerequisites](../cached-qwen/README.md). The worker checks hashes before and after copying, requests CPU execution and shares the search worker's job and pipe bounds with a 120-second overall deadline. No download, service or remote fallback. Allow space for a temporary model copy. Cancellation retries scratch cleanup for up to ten attempts; forced shutdown or locked files may leave `%TEMP%/local-ai-toolkit/explorer-answer-<guid>`.

## Synthetic checks

```powershell
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll --smoke
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll --smoke --semantic
dotnet examples/knowledge-explorer/bin/Release/net11.0-windows/Explorer.dll --smoke --semantic --qwen
```

`--semantic` requires actual MiniLM ranking. `--qwen` independently requires real Qwen generation rather than the injected synthetic response. The combined run must retrieve the garden notice and return the exact quote at `[8,45)`. All open WPF windows, exercise controls and the import handler with temporary synthetic files, then exit. Checks include forged output, unsupported questions, cancellation of an answer worker tree and late completion after revocation. The search lifecycle checks close a window during a delayed search and let a parent exit with a child holding the output pipes to verify deadline fallback. To test the smoke harness itself, append `--close-early` to the first command: expect exit **1**, not success, and no `smoke.png`.

Smoke runs delete any prior `smoke.png` and `answer-smoke.png` beside the executable before opening the window. Nonblank app-only renders are saved there when available (answer capture only with `--qwen`); a capture warning leaves visual review pending. These checks do not automate the Windows file picker, native input, assistive technology or human acceptance.

The semantic worker waits for a start byte before launching descendants. The app sends that byte only after attaching a private Windows kill-on-close job. Closing the window cancels the search without waiting for process exit on the dispatcher. A single deadline covers startup, stdin, process exit and both output drains (16,384 characters each). Environments that disallow job assignment use keyword fallback. Windows process termination is asynchronous; forced stops can leave temporary model copies as noted above.
