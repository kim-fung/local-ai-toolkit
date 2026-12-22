# Library desk · Electron or plain Node

The toolkit's `validate` command compares generated inputs with the original starter. Intentional edits will fail that comparison. Review the differences and run this project's scripts below to test your customized copy.

Use PowerShell 7 and Node 22+ on Windows. No install or package manager is needed. From this folder:

```powershell
./lait build --apply
./lait test --apply
./lait run --run-local --smoke
./lait run --run-local
```

`./lait --help` lists this project's commands. `./winai` is the legacy spelling. `--run-local` allows the sample to run; it does not enable inference.

Build checks source files only. Test and smoke run plain Node checks with simulated replies, never a desktop window or model. For a window, set `$env:WINAI_ELECTRON` to the absolute local path of a trusted, current `electron.exe` before running `./run.ps1`. Otherwise Node prints the selected example. Set `capability.txt` to `chat` or `search`. Edit the three synthetic notices and sample question in `desk.cjs`. Offline chat uses simple rules. Offline search returns original notices containing every whitespace-separated term, ignoring case. Try `blue box` or part of a word.

The sandboxed renderer gets only setup and question methods through the isolated preload. The main process checks the sending frame and owns the model choice. Replies render as text. Do not load remote pages or expose raw IPC.

Search never sends queries to a model. `./run.ps1 -RunLocal` refuses search with exit 2. Use `./run.ps1` instead.

The desktop launcher waits for the configured application to close and propagates its exit code. For chat, names containing `cloud` or `remote` are rejected before generation. A name check alone cannot verify the service’s behavior.

For optional **chat** generation, verify an already running **local-only** Ollama service and installed model. Set `$env:WINAI_MODEL` to that exact `name:tag`, then use `./run.ps1 -RunLocal`. This sends the notices and submitted question (the built-in example in console mode) to `http://127.0.0.1:11434/api/generate`. No discovery, redirects or pulls. Loopback does not guarantee the service stays offline. Use only synthetic text and no cloud models. Missing configuration, errors or a 60-second timeout fall back to labeled sample results. Check generated answers yourself.
