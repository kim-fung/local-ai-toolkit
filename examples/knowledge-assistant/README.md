# Knowledge assistant · WinUI 3

**Featured example.** See [all examples](../README.md).

Windows x64 checkout example. Use PowerShell 7 in this directory. Requires the existing [reviewed WinUI feed](../winui-local-ai/README.md), x64 SDK 11.0.101 and its runtime. Build verifies the same eight archives and locked graph with the sibling local feed as the sole source. No acquisition or registration step.

```powershell
pwsh -NoProfile -File ./build.ps1
pwsh -NoProfile -File ./test.ps1
pwsh -NoProfile -File ./test.ps1 -RunLocal
./bin/Release/net11.0-windows10.0.26100.0/Assistant.exe
```

Keep the checkout layout. `-RunLocal` additionally exercises the existing MiniLM and Qwen caches and pinned CPU runtime used by [Knowledge Explorer](../knowledge-explorer/README.md). It needs enough temporary space to stage verified model copies. The app starts with both model options off. Model errors do not silently switch providers. Turn the options off to retry without models. No server or online provider.

## Try it

Create a named library, then enter the absolute path to a local UTF-8 `.txt` or `.md` file and choose **Import or update**. Markdown is searched as text. No folder scan, PDF parser, link following or rich rendering. Try two separate lines:

```text
The garden workshop is in Maple Hall.
The garden workshop starts at noon.
```

Ask **Where is the garden workshop?** or **When does the garden workshop start?**. Enter runs the search. Inspect a match to see its file, one-based line, half-open UTF-16 span after BOM removal and newline normalization, and nearby text. Inspecting another passage clears the previous answer. History restores a question, not an old answer.

Keyword overlap and optional quantized MiniLM dot product contribute 55% and 45% to ranking; scores are not probabilities. Semantic-only matches need a score of 0.34. The cached tokenizer is English-oriented; rejected passages remain keyword-only. New passages are embedded on the next hybrid search, in batches of 28. Reimporting a changed path reuses unchanged passage terms and vectors. A duplicate normalized body is rejected. Limits: eight libraries, 16 fixed-drive files and 256 passages per library, 256 KiB per file, 220 UTF-16 units per passage, 200 per question. Use trusted ordinary local files, not synchronized folders or mutable links.

Direct answers require one matching complete line with an exact subject, punctuation and a supported form: `X is in Maple Hall.` or `X is in Room 12.`, `X starts at noon.` (also midnight or 24-hour HH:mm), or `X is Y.` for a simple “What is X?” definition. Qwen receives only that line and question via a local pipe; a different completion is refused. No open-ended synthesis or independent fact checking. Unsupported questions can still return ranked evidence.

## Local data and checks

Creating a library opts into Windows user-protected storage at `%LOCALAPPDATA%\LocalAIToolkit\KnowledgeAssistant\libraries.v1`. The encrypted snapshot contains names, paths, source copies, indexes and at most ten distinct recent questions per library. Other processes under the same user are not isolated. Reopening loads these copies and checks the active library's original files. Visible matches are rechecked on inspection and every three seconds, not continuously. Missing or changed originals block answers; explicitly reimport or remove them. External deletion does **not** erase the saved copy. File changes through the app clear that library's history. Clear history, remove a file or delete a library to discard stored data. Deleting the last library removes the snapshot, not the originals. No secure overwrite or backup cleanup guarantee.

Tests drive the native window with disposable synthetic files in a unique build-output subdirectory, removed in `finally`. App-only `empty.png`, `answer.png` and `narrow.png` remain beside the executable for inspection with synthetic display paths. These are functional smoke checks, not human accessibility acceptance or general retrieval benchmarks.

Search ranks the entire selected snapshot or fails. If a source is temporarily locked, release it and retry. The smoke test locks a conflicting source and verifies that retry sees both facts. It also verifies that a rejected second window does not keep the library locked after the first closes.

For isolated launcher checks only, set `LAIT_ASSISTANT_TEST_ID` in the child process environment to a fresh 32-digit hexadecimal GUID. This selects a separate instance name and a synthetic store beside the executable instead of opening your libraries. Launching alone creates no store. Do not set this globally or use it with real files.
