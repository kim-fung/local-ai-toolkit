# Can this reader ship offline?

A desktop app proposes bundling a fictional text reader. Compare two workloads before scheduling target tests. Run from the repository root with PowerShell 7. The example reads local data only. It needs no additional modules, inventory, downloads, model files or elevation.

```powershell
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1 -Scenario long-context
pwsh -NoProfile -File examples/deployment-preflight/test.ps1
```

| Manifest | File | Runtime peak | Expected result |
|---|---:|---:|---|
| [Compact](compact.psd1) | 640 MiB | 1536 MiB | `CANDIDATE` for testing, exit 0 |
| [Long context](long-context.psd1) | 640 MiB | 3072 MiB | `BLOCKED: memory`, exit 2 |

Both fit the 768 MiB artifact allowance. Only compact fits the separate 2048 MiB runtime budget. The figures are synthetic. For a real estimate include loaded weights, working buffers, caches and concurrent requests. Measure startup and sustained peak on the target with the largest supported input. Check package dependencies and update space separately.

## Try a second failure

```powershell
$plan = Import-PowerShellDataFile ./examples/deployment-preflight/long-context.psd1
$plan.RedistributionApproved = $false
& ./examples/deployment-preflight/preflight.ps1 -Plan $plan
$LASTEXITCODE
```

Expect both `rights` and `memory` blockers and exit 2. Reducing context leaves the redistribution issue open. Resolve every reported blocker before retesting. The [tests](test.ps1) also remove each required field, try misleading strings such as `'false'`, and check exact budget boundaries. A passing suite prints `PASS` and exits 0.

## Review the plan by hand

The [script](preflight.ps1) uses one fixed application policy. Apply these checks independently:

- **Network:** require `bundled` delivery and `RequiresNetwork = $false`. Check setup, first launch and inference on a clean offline target. Include runtime dependencies and any activation step.
- **Target:** match `win-x64` and the fictional `ReaderCPU-2` runtime. If either differs, review the build, OS requirements, model format and operator support, then test loading and expected output on the intended target.
- **Budgets:** require positive whole MiB within both limits. If peak is unknown, measure it. After changing model or workload, repeat quality and memory checks.
- **Fallback:** require `manual` entry. Test the missing-model and failed-inference paths with synthetic text. Preserve the user's work and keep it local.

This checks declarations only. Extra fields have no effect. A candidate still needs independent rights review and real target evidence for compatibility, resource use, quality, network behavior and fallback. The example runs no inference and makes no device placement or release claim.
