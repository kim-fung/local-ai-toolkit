# Library desk · WinUI 3

A desktop starter for a fictional library. Start with synthetic examples, then change `Providers.cs` to fit your application. No checkout, model, service, camera or personal files are needed for the default experience.

## Build, test and open

Use an interactive Windows x64 desktop with PowerShell 7, the x64 **.NET SDK 11.0.101** and matching .NET runtime already installed. Keep the source and its private build caches in a trusted writable directory on fixed local storage, without links or inherited build customizations. From this generated directory, the launcher runs each script in a new process. Stop on errors.

```powershell
./lait build --feed 'C:\Approved\feed' --apply
./lait test --apply
./lait run --run-local
```

`./lait --help` lists this project's commands. `./winai` is the legacy spelling. `--run-local` allows the sample to run; it does not enable inference.

Replace the example path with the absolute path to a trusted directory containing **only** the eight existing archives in [feed.csv](feed.csv). If already staged, the original WinUI example’s `.local/feed` works, as does a separate copy. Review license terms before use. Do not substitute versions or bypass verification. Missing prerequisites? Stop and obtain approval separately.

The build checks sizes and SHA-256, verifies NuGet signatures with offline revocation, then restores the locked graph using only that directory and project-private `.local` caches. It checks the resolved source and package folder before building Release without restore. No live vulnerability audit or online revocation check. Protect the source, feed and cache from modification during and between builds. This is an unpackaged app with **app-local Windows App SDK**, not a self-contained .NET distribution. Keep the entire output directory intact. No registration, installer or publishing step.

`run.ps1` never builds. `test.ps1` runs `run.ps1 -Smoke`: it opens the real window, checks all five rule paths, image encoding, the configured flow, cancellation, stale replies, failure and recovery, saves the sample window as `bin/Release/net11.0-windows10.0.26100.0/smoke.png`, then exits. Smoke takes precedence over `-RunLocal`: the script forwards only `--smoke`, without requiring a model. The app independently hides and disables **Ask model** and does not attach its handler even if passed both `--local` and `--smoke`. Smoke checks programmatic UI state, not human acceptance or model quality.

## Try the configured task

The generator sets `capability.txt` once; the build copies it into the output. The unmodified template uses `knowledge`.

| Value | Try | Built-in behavior |
|---|---|---|
| `knowledge` | When does the library open? | First matching notice with source number |
| `search` | blue box | Original notices containing every whitespace-separated term in source order. Terms match substrings regardless of case. |
| `chat` | Hello, then try returns | Single-turn greeting or notice-based reply, no history |
| `vision` | Switch to Back door | Classify the generated sign by background color |
| `ocr` | Switch to Back door | Decode EXIT by matching fixed-grid letter masks |

The rules are not AI. Text lookup compares longer keywords with three notices; it does not infer synonyms. Image rules work only on the two generated signs in `Sign.cs`.

## Optional local inference

Search never sends queries to a model. **Ask model** stays hidden for search, and `./run.ps1 -RunLocal` refuses it with exit 2. Use `./run.ps1` instead. The following instructions apply only to the other capabilities.

Only if you already have a trusted, **local-only** Ollama server on `127.0.0.1:11434` and an installed model, set `WINAI_MODEL` in your current shell to its exact `name:tag`. Each part must start with an ASCII letter or digit and contain only ASCII letters, digits, dots, underscores and hyphens. Both parts reject `cloud` or `remote` anywhere, regardless of case. In manual mode the script rejects invalid selections; launching the app directly with an invalid selection leaves only the rules available. Use a vision-capable model for vision or OCR. Never select a forwarding service. Verify server configuration, logging and model terms independently; neither the name filter nor a loopback address can detect a forwarding alias or guarantee what the server does.

```powershell
$env:WINAI_MODEL = 'your-installed-model:tag' # replace this example
pwsh -NoProfile -File ./run.ps1 -RunLocal
```

Choose **Ask model** to send the current text (plus the notices for knowledge) or generated PNG and task prompt to `/api/generate`. Use synthetic inputs only. No discovery, downloads, redirects or proxy. The primary button still runs the rules. Check generated results against the sample; they can be wrong. On failure check the service and model, retry or use the rules. Cancel, edit the input or close the window to stop waiting and discard late replies. Server-side computation may continue. The HTTP timeout is 60 seconds.

To replace the backend, implement `IProvider.AnswerAsync(Request, CancellationToken)` and wire it into the opt-in action in `App.xaml.cs`. Preserve explicit consent, cancellation and recovery. Rebuild and rerun smoke after changes.
