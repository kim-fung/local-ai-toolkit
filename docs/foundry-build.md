# Check the Foundry Local C# binding on Windows

The [notes example](../examples/foundry-local-notes/README.md) has dependency-free workflow tests with a fake. The checks below compile the actual `Program.cs` and `Workflow.cs` against `Microsoft.AI.Foundry.Local` 2.5.0. None runs Notes.

## Strict offline qualification

From a trusted local checkout on a local disk (no network mounts, redirects or cloud placeholders), use PowerShell 7.2+ in a fresh process. No restore, build, SDK assembly load, model access or manager startup is needed.

```powershell
pwsh -NoProfile -NonInteractive -File examples/foundry-local-notes/qualify-offline.ps1
# Expected: exit 3 with the reviewed full feed; exit 2 on invalid or missing evidence.
pwsh -NoProfile -NonInteractive -File examples/foundry-local-notes/tests/qualify-offline.ps1 -Full
# Expected: exit 0. Omit -Full to run only the four negative cases without packages.
```

The [check](../examples/foundry-local-notes/qualify-offline.ps1) pins the SHA-256 of the full lock (UTF-8, LF) and of a manifest of the reviewed archives. Manifest format: ordinal-sorted lowercase filenames, one space and uppercase whole-file SHA-256 per line, UTF-8 with LF separators and no trailing newline. Extra unlocked archives are ignored. These pins detect changes, not publisher identity. The test uses disposable fixtures under `.local-deps` for unexpected arguments, changed lock, absent packages and substituted contents.

**Observed: blocked at isolation, exit 3.** All 17 archives matched (270,976,886 bytes). The check read `lib/net9.0/Microsoft.AI.Foundry.Local.xml` inside the pinned 2.5.0 package. `Configuration.DisableNonessentialTelemetry` permits a minimal `ProcessInfo` event and an empty `CatalogUrls` defaults to Azure. This is evidence of possible activity, not an observed transmission. [Microsoft Learn's architecture overview](https://learn.microsoft.com/azure/foundry-local/concepts/foundry-local-architecture) describes offline inference from cache, not silent initialization. `ExternalUrl` describes an external service's cache and skips local model scans; it is not an embedded offline switch.

There is no launch override. Before adding an inference run, require **all** of the following:

1. A supported, version-specific contract preventing telemetry (including ProcessInfo), catalog refresh, provider acquisition and other network attempts **before** manager creation. A firewall alone cannot prevent attempted calls.
2. An independently verified, already egress-denied disposable environment with no access to the user's profile or catalog. Use a bounded child process, private temporary `AppDataDir`, `ModelCacheDir`, `LogsDir` and scratch directories, no shared host, web listener or external service. Confirm cleanup on timeout and normal exit.
3. An approved, digest-verified private copy of compatible CPU GenAI assets with tokenizer, template and context checked. Do not point Notes at the user's cached Qwen or assume prior use proves SDK compatibility. Register only in the disposable catalog; verify variant, path and cache before load.

Only then test a synthetic request, terminal response, unload and cleanup. Neither this check nor the separate manual procedure authorizes using the user's catalog under strict isolation.

### What the 2.5.0 controls establish

The [current Microsoft SDK reference](https://learn.microsoft.com/azure/foundry-local/reference/reference-sdk-current) is not a version pin. For the exact C# surface, inspect the XML in the verified archive above. `UseSharedHost = false` selects in-process hosting, not a sandbox. `AppDataDir`, `ModelCacheDir` and `LogsDir` select locations; they do not prove that all writes stay there. `AdditionalSettings` is a string map, not documentation of a supported all-telemetry or no-refresh setting. Asking for `CatalogType.Local` **after** manager creation cannot establish silence during startup. No reviewed control guarantees all the prerequisites above. The qualification script remains read-only and does not launch Notes.

### Adapter verification boundary

The [versioned streaming guide](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/sdk_v2/INFERENCING.md) and package XML describe sequential requests, retained history and `FinalResponse`. Both locked builds compile the `ChatSession` adapter, including preflight, streaming, cancellation and `TurnCount`. The [fake tests](../examples/foundry-local-notes/tests/Program.cs) exercise one load across two independent sessions and optional two-turn structured review within each. They hold a terminal response open, reject invalid JSON and stale history, and verify disposal before unload. They never initialize the SDK.

A later connected run is recorded in the [notes example](../examples/foundry-local-notes/README.md#observed-run-22-december-2026). Still unverified: history isolation, native cancellation latency and release, provider placement, model adherence to the requested JSON shape and factual accuracy. The [2.5.0 FAQ](https://github.com/microsoft/Foundry-Local/blob/v2.5.0/README.md) describes cooperative cancellation; it does not replace an external child deadline. No approved disposable catalog, child containment or system-write boundary was established.

## Optional local build

Use Windows x64, x64 PowerShell 7 and an installed .NET 11 SDK with targeting and apphost packs. The verified SDK was 11.0.101. Start with a trusted checkout and a private, project-local `.local-deps` directory. An owner must first stage the reviewed `.nupkg` files for the chosen lock in `examples/foundry-local-notes/.local-deps/feed/` (11 managed or 17 full, listed below). Use the original `id.version.nupkg` filenames. No packages are distributed with this example.

From the repository root, choose one:

```powershell
# Managed API only
pwsh -NoProfile -File examples/foundry-local-notes/check-managed.ps1

# Full locked build, no native execution
pwsh -NoProfile -File examples/foundry-local-notes/check-managed.ps1 -Full

# Full locked build plus DLL loading (executes native initialization code)
pwsh -NoProfile -File examples/foundry-local-notes/check-managed.ps1 -Full -LoadNative
```

The script uses [offline.config](../examples/foundry-local-notes/offline.config), a local folder source with fallback folders cleared. It redirects CLI home, NuGet caches, scratch, temporary files and build outputs under the ignored `.local-deps/` directory. It disables build servers, workload update notifications, development certificate generation and tool PATH setup. Restore uses offline certificate revocation checks and skips NuGet auditing. Review advisories and trust separately before staging. Use an isolated machine with egress blocked if network silence is required.

`CheckManagedApi=true` selects [managed.lock.json](../examples/foundry-local-notes/managed.lock.json) and [prunes](https://learn.microsoft.com/nuget/consume-packages/package-references-in-project-files#prunepackagereference) `Microsoft.AI.Foundry.Local.Runtime` 2.5.0 and its dependencies. The script forces a locked restore and a nonincremental Release build of `Notes.csproj` for `net11.0/win-x64`. A fresh isolated package cache passed with zero warnings and zero errors. No SDK API edits were needed.

`-Full` uses the ordinary project's [packages.lock.json](../examples/foundry-local-notes/packages.lock.json), without pruning the runtime. It also passed a fresh locked restore from the folder feed and Release build with zero warnings and zero errors. Both modes remove their temporary cache and output on exit. Neither changes the staged feed.

`-LoadNative` additionally starts a fresh PowerShell child. The [probe](../examples/foundry-local-notes/probe-native.ps1) copies only five DLLs to a private directory, verifies all five SHA-256 hashes against the reviewed package assets, then uses absolute paths and [restricted dependency search](https://learn.microsoft.com/windows/win32/api/libloaderapi/nf-libloaderapi-loadlibraryexw) (DLL directory and System32). Each load and release succeeded: `onnxruntime_providers_shared.dll`, `onnxruntime.dll`, `onnxruntime-genai.dll`, `Microsoft.Windows.AI.MachineLearning.dll` and `foundry_local.dll`. This tests the Windows loader, not delayed dependencies or SDK initialization. No host executable, manager, catalog or model was started.

**Embedded inference remains untested.** No approved model was staged in the isolated workspace. The 2.5.0 SDK's `Configuration` XML documentation says an empty `CatalogUrls` defaults to the Azure catalog and `DisableNonessentialTelemetry` still permits a minimal ProcessInfo event. Notes also uses a fixed ProgramData model path and defaults to per-user SDK data. Do not use the build check as proof of isolation. Before registration or inference, require an approved model, disposable isolated profile and verified outbound block. Follow the example's manual acceptance procedure for device placement, disconnected operation and output quality.

## Package evidence

These are compressed package bytes from the [NuGet Gallery](https://www.nuget.org/packages/Microsoft.AI.Foundry.Local/2.5.0). For each ID and version, the public [metadata record](https://www.nuget.org/api/v2/Packages(Id='Microsoft.AI.Foundry.Local',Version='2.5.0')) gives `PackageSize`, dependencies, license URL and SHA-512 `PackageHash`. Verify the whole archive against that hash, not the lock's `contentHash`. All packages below list the [MIT license](https://licenses.nuget.org/MIT). Check bundled third-party notices separately before redistribution. Model licenses are separate.

| Locked package | Version | Bytes |
| --- | --- | ---: |
| Microsoft.AI.Foundry.Local | 2.5.0 | 749,757 |
| Betalgo.Ranul.OpenAI | 9.1.0 | 2,564,819 |
| Microsoft.Bcl.AsyncInterfaces | 9.0.0 | 97,963 |
| Microsoft.Extensions.AI.Abstractions | 9.5.0 | 709,941 |
| Microsoft.Extensions.Configuration | 9.0.0 | 159,967 |
| Microsoft.Extensions.Configuration.Binder | 9.0.0 | 366,133 |
| Microsoft.Extensions.DependencyInjection | 9.0.9 | 291,794 |
| Microsoft.Extensions.Diagnostics | 9.0.0 | 137,507 |
| Microsoft.Extensions.Http | 9.0.0 | 259,229 |
| Microsoft.Extensions.Logging | 9.0.9 | 201,105 |
| Microsoft.Extensions.Options.ConfigurationExtensions | 9.0.0 | 117,122 |
| **Locked total** | | **5,655,337** |

The initial review also staged six MIT packages that .NET 11 omitted from the lock. These are unnecessary for this build:

| Additional package | Version | Bytes |
| --- | --- | ---: |
| Microsoft.Extensions.Configuration.Abstractions | 9.0.0 | 127,574 |
| Microsoft.Extensions.DependencyInjection.Abstractions | 9.0.9 | 241,415 |
| Microsoft.Extensions.Diagnostics.Abstractions | 9.0.0 | 130,830 |
| Microsoft.Extensions.Logging.Abstractions | 9.0.9 | 778,174 |
| Microsoft.Extensions.Options | 9.0.9 | 454,112 |
| Microsoft.Extensions.Primitives | 9.0.9 | 176,250 |

All 17 packages from `globalcdn.nuget.org` matched the published lengths and SHA-512 hashes (total compressed package size: **7,563,692 bytes**, excluding metadata, protocol overhead and expanded disk usage). No models were acquired.

### Full lock and new transfer ledger

Reuse the first table **except** `Microsoft.Extensions.AI.Abstractions` 9.5.0. Add these seven packages, including its replacement 9.8.0. The full lock contains 17 distinct archives (**270,976,886 bytes**); its RID section repeats three entries, not three more transfers.

| New package | Version | Bytes |
| --- | --- | ---: |
| Microsoft.AI.Foundry.Local.Runtime | 2.5.0 | 52,629,452 |
| Microsoft.ML.OnnxRuntime | 1.32.0 | 184,391,411 |
| Microsoft.ML.OnnxRuntimeGenAI.Foundry | 0.20.0 | 26,406,795 |
| Microsoft.ML.OnnxRuntime.Managed | 1.32.0 | 1,045,776 |
| Microsoft.ML.OnnxRuntimeGenAI.Managed | 0.20.0 | 305,061 |
| Microsoft.Extensions.AI.Abstractions | 9.8.0 | 799,377 |
| System.Numerics.Tensors | 9.0.0 | 453,618 |
| **Additional total** | | **266,031,490** |

Each package from `globalcdn.nuget.org` was verified against its published size and SHA-512. No models were acquired.
