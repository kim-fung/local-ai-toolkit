# Check the Foundry Local C# binding on Windows

The [notes example](../examples/foundry-local-notes/README.md) has two independent checks. Its dependency-free tests exercise workflow behavior with a fake. The optional build below compiles the actual `Program.cs` and `Workflow.cs` against `Microsoft.AI.Foundry.Local` 2.5.0. It never runs Notes.

## Optional local build

From the repository root, in a fresh process:

```powershell
pwsh -NoProfile -File examples/foundry-local-notes/check-managed.ps1
```

The script uses [offline.config](../examples/foundry-local-notes/offline.config), a local folder source with fallback folders cleared. It redirects CLI home, NuGet caches, scratch, temporary files and build outputs under the ignored `.local-deps/` directory. It disables build servers, workload update notifications, development certificate generation and tool PATH setup. Restore uses offline certificate revocation checks and skips NuGet auditing. Review advisories and trust separately before staging. Use an isolated machine with egress blocked if network silence is required.

`CheckManagedApi=true` selects [managed.lock.json](../examples/foundry-local-notes/managed.lock.json) and [prunes](https://learn.microsoft.com/nuget/consume-packages/package-references-in-project-files#prunepackagereference) `Microsoft.AI.Foundry.Local.Runtime` 2.5.0 and its dependencies. The script forces a locked restore and a nonincremental Release build of `Notes.csproj` for `net11.0/win-x64`. A fresh isolated package cache passed with zero warnings and zero errors. No SDK API edits were needed.

**Do not run the resulting DLL.** The ordinary project still requests the native dependency graph. That graph was neither restored nor locked here. The check cannot establish native loading, device placement, registration, disconnected operation, inference or output quality. Those require separate approval and the example's manual acceptance procedure.

## Package evidence

These are compressed package bytes from the [NuGet Gallery](https://www.nuget.org/packages/Microsoft.AI.Foundry.Local/2.5.0). For each ID and version, the public [metadata record](https://www.nuget.org/api/v2/Packages(Id='Microsoft.AI.Foundry.Local',Version='2.5.0')) gives `PackageSize`, dependencies, license URL and SHA-512 `PackageHash`. All packages in both tables list the [MIT license](https://licenses.nuget.org/MIT). Check bundled third-party notices separately before redistribution. Model licenses are separate.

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

The excluded [runtime 2.5.0](https://www.nuget.org/packages/Microsoft.AI.Foundry.Local.Runtime/2.5.0) (52,629,452 bytes) requires [ONNX Runtime 1.32.0](https://www.nuget.org/packages/Microsoft.ML.OnnxRuntime/1.32.0) (184,391,411) and [ONNX Runtime GenAI Foundry 0.20.0](https://www.nuget.org/packages/Microsoft.ML.OnnxRuntimeGenAI.Foundry/0.20.0) (26,406,795). These three MIT packages alone total **263,427,658 bytes** before further dependencies. Only metadata and licenses were reviewed for this branch.
