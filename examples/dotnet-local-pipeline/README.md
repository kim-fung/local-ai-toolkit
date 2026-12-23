# Switch a local summary provider without replaying output

**Experiment.** See [all examples](../README.md).

This console example **does not run a model**. Two in-process providers simulate a busy trial and a working incumbent. The caller keeps one `IProvider` contract for both. No SDK for inference, model files, cloud client or external packages are needed.

From this directory with PowerShell and .NET SDK 11.0.101 already installed:

```powershell
pwsh -NoProfile -File ./check.ps1
```

The script disables CLI telemetry and workload update checks for its process, builds Release with warnings as errors and runs 21 deterministic checks, including empty completions on both providers. Expect `1..21` with all `ok` and exit 0. The project uses its own source-free NuGet.Config, locked empty dependency graph and disabled audit. Only `bin/` and `obj/` are build outputs.

Try both routes after building:

```powershell
dotnet ./bin/Release/net11.0/Pipeline.dll
dotnet ./bin/Release/net11.0/Pipeline.dll --rollback
```

Both print `Noon meeting; bring tea. [Complete]` once. Rollback omits the trial entirely for a **new** request; it cannot undo prior effects.

## Adapt it

1. Implement `IProvider` in place of either script in `Program.cs`. Keep the immutable request and caller token intact. Emit chunks serially, only during the call. Observe cancellation in the adapter and propagate errors; don't convert exceptions or refusals into availability failures.
2. Register a `Route` only after checking the actual model, language, output semantics, provisioning and data boundary. `Pipeline.cs` checks local destination and exact language before opening a provider. These declarations are trusted inputs, not network enforcement or proof of equivalence. Never label a cloud-backed client local.
3. Return `UnavailableBeforeEffects` only for a known availability failure **before any possible side effect**. Only this outcome with zero published chunks allows one qualified incumbent attempt. Even with no visible text, an uncertain tool dispatch means `PossibleEffect`. Reconcile it before any manual restart. Treat any non-complete result or exception as unsuccessful; don't append a fresh answer to partial output.

`Checks.cs` asserts factory order, emitted chunks, final outcome and request/token identity. It tests policy, not real inference quality, hardware, model readiness, network isolation or durable exactly-once delivery.
