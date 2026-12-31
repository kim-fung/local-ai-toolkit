# Library desk · .NET console

`run.ps1 -RunLocal` exits 2 when inference is unavailable even though it displays a sample. Normal sample and smoke modes require no service. Exit 0 for a model request indicates a response, not verified answer quality.

Use PowerShell 7 and the .NET SDK 9 or later. `Desk.csproj` is an ordinary project with no packages, so you can also open it in Visual Studio. From this folder:

```powershell
./lait build --apply
./lait run --run-local
./lait run --run-local --smoke
./lait test --apply
```

`./lait --help` lists this project's commands. `--run-local` allows the sample to run; it does not enable inference.

For a `search` starter, try `./run.ps1 -Query 'blue box'`. Without `-Query` the example searches for `printing`. Use nonblank synthetic text. Search returns each original notice containing every whitespace-separated term, ignoring case. A term can match part of a word. `-Smoke` uses only the fixed example. Search never sends queries to a model. `-RunLocal` reports inference unavailable, shows the built-in result and exits 2.

Try changing `level two` to `level three` in `Program.cs`. Then run `./run.ps1 -Query 'three'` and `./run.ps1 -Query 'two'`. It rebuilds first. Only the first should match. In `test.ps1`, replace the `'two'` line with `'three' = '[B] Printing is on level three.'` too. `./lait validate` in the toolkit then lists the files you changed. Building and running still work.

The build script targets your installed SDK, so it downloads nothing. Only `bin/` and `obj/` are generated. Set `capability.txt` to `chat`, `vision`, `search` or `knowledge`. Edit the question, PNG and notices in the source to customize the example. Offline results are a scripted greeting, a known image label, keyword matches or a cited notice, not model predictions. Smoke always stays offline. Test rebuilds and checks all four samples.

For optional inference in chat, knowledge or vision, verify your already running Ollama service is local-only and the model is installed, then set `$env:LAIT_MODEL` to its exact `name:tag` and run `./run.ps1 -RunLocal`. Vision needs an image-capable model. Only the synthetic request goes to `http://127.0.0.1:11434/api/generate` (no proxy, redirects, discovery or pulls). A loopback address cannot guarantee what the service does with data. Do not use remote models or private inputs. Missing configuration, service errors or a 60-second timeout produce a labeled sample instead. Check model answers and citations yourself.
