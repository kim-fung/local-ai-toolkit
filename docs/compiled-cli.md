# Local AI Toolkit: optional compiled launcher (`lait.exe`)

[lait.ps1](cli.md) is the primary command. This Windows launcher is portable **with its trusted checkout**, not a standalone executable. It needs the .NET 10 or 11 runtime and `Program Files\PowerShell\7\pwsh.exe`. For other PowerShell locations, call the script directly. No install, PATH entry, profile edit or service is needed.

## Build and compare

From the checkout root in a fresh PowerShell session with the .NET 10 or 11 SDK and its matching host pack already installed. The .NET 10 SDK builds into `net10.0` instead of `net11.0`, so change the path below to match:

```powershell
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
dotnet build ./cli/lait.csproj -c Release --disable-build-servers
$lait = (Resolve-Path ./cli/bin/Release/net11.0/lait.exe).Path
& $lait --version
& $lait help
pwsh -NoProfile -NonInteractive -File ./cli/test.ps1
```

The Windows build produces one launcher, `lait.exe`. It loads `lait.dll`, delegates only to the checkout's root `lait.ps1`, and prints `lait 1.0.0-beta.5` for `--version`.

The project has no package references. Its `NuGet.Config` clears feeds; build generates local SDK assets in `cli/obj`. If packs are missing, stop rather than adding a feed. Subsequent builds can use `--no-restore`. Keep the output layout intact. The launcher resolves the script relative to the binary, not the working directory, and starts PowerShell with `-NoProfile -File` and separate argument tokens. The caller's working directory and standard streams pass through. Quote for your calling shell; the launcher cannot recover tokens already expanded by that shell.

## Parity matrix

`cli/test.ps1` runs `lait.exe` from a disposable directory under `cli/obj` with decoy entry points. It compares stdout, stderr and process status against direct PowerShell invocation.

| Coverage | Expected result |
|---|---|
| No arguments, `--version`, `models --help`, `setup` | Same text, exit 0 |
| Unknown command, missing project, empty destination | Usage error, exit 2 |
| Export to missing parent with `--apply` | Operational error, exit 1 |
| Relative `review & details.json` | Preview writes nothing; exact `--apply` creates identical blank reports in caller directory, exit 0 |
| `-App`, `--apply=true`, duplicate grant | No report, exit 2 |
| Isolated script probe | Spaces, embedded quote, trailing backslash, empty argument, shell punctuation and permission tokens survive unchanged; exit 37 |
| Missing `lait.ps1` | Launcher error on stderr, exit 1; no fallback to `local-ai-toolkit.ps1` or the working directory |
| `completion powershell` | Launcher-only source output, exit 0; syntax checked without registration |

The suite does not exercise real models, app launches, interactive prompts, hardware checks or installation. Other commands delegate to the same parser and retain its permissions; this is not a sandbox.

## Completion and private packaging

`& $lait completion powershell` prints PowerShell source for `lait` and `lait.exe`. The exact lowercase argument pair `completion powershell` is reserved. Review the source before using it in a session. Suggestions are static top-level commands, not permission switches. Nothing is registered automatically.

For a future private archive, a manifest could record schema version, checkout revision and CLI version, Windows architecture, required runtimes, relative entry point, and a SHA-256 inventory of the apphost, DLL, runtimeconfig, deps file and matching reviewed checkout payload. Verify the signed manifest and paths before extraction into a fresh private directory, preserving `cli/bin/Release/net11.0` below the checkout root. Exclude local outputs, reports, caches, model weights and credentials. Signing and registration are not part of this prototype.

## Install as a .NET tool

You can also pack the launcher with its scripts, templates and guides, then run `lait` from any folder. It is **not on NuGet.org**; you build the package from a clean checkout:

```powershell
./cli/package.ps1 -Destination C:\work\lait-feed
./cli/test-package.ps1
```

The test packs again, installs into a temporary folder, runs seven commands and removes everything. The package holds committed files only and no models.
