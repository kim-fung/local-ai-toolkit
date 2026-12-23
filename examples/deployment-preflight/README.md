# Can this reader ship offline?

**Experiment.** See [all examples](../README.md).

A desktop app proposes bundling a fictional text reader for a mixed x64 and Arm64 fleet. Compare two workloads and check both packages before scheduling target tests. Run from the repository root with PowerShell 7. The scripts read synthetic manifests only. They need no additional modules, inventory, downloads, model files or elevation.

**Memory budgets:** 2,048 MiB on x64 and 1,536 MiB on Arm64. A model's file size cannot predict peak memory. Measure the largest supported input and intended concurrency on each approved target before shipping. A blocked scenario is an expected result in this exercise.

Read `$LASTEXITCODE` in the same PowerShell session immediately after each `pwsh` call. A terminal wrapper may report a generic failure code instead. Exit 2 with `BLOCKED: memory` is a policy decision. A missing script, unexpected output or any other failure is a reason to stop and investigate.

```powershell
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1 -Scenario long-context
$LASTEXITCODE # 2: expected memory refusal on the fictional x64 target
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1 -Scenario compact
$LASTEXITCODE # 0: back to the compact test candidate
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1 -Scenario arm64
pwsh -NoProfile -File examples/deployment-preflight/fleet.ps1
pwsh -NoProfile -File examples/deployment-preflight/fleet.ps1 -Scenario failed-update
pwsh -NoProfile -File examples/deployment-preflight/test.ps1
```

Returning to `compact` selects the previous synthetic manifest. No software was installed or rolled back, and the longer-input requirement remains unmet. The long-context fixture is x64 only; the Arm64 and fleet scenarios exercise different conditions. Measure peak usage again at the largest input before revisiting that proposal.

| Manifest | File | Runtime peak | Expected result |
|---|---:|---:|---|
| [Compact](compact.psd1) | 640 MiB | 1536 MiB | `CANDIDATE` for testing, exit 0 |
| [Long context](long-context.psd1) | 640 MiB | 3072 MiB | `BLOCKED: memory`, exit 2 |
| [Arm64](arm64.psd1) | 640 MiB | 1408 MiB | `CANDIDATE` for testing, exit 0 |

All three fit the 768 MiB bundle allowance. Long context exceeds the x64 runtime budget despite having the same file size. All numbers and compatibility rules here are fictional application policies.

## Troubleshoot a fleet hold

[Fleet preflight](fleet.ps1) requires exactly one matching plan for each of `win-x64` and `win-arm64`. The default pairs compact with Arm64 and exits 0. `failed-update` changes the Arm64 plan in memory. Expect x64 to remain a candidate, four Arm64 blockers and `FLEET BLOCKED` (exit 2). Read the final status before scheduling fleet tests.

| Blocker | What to check before retrying |
|---|---|
| `graph` | The update reused the x64 opset 18 export. Restore the reviewed Arm64 opset 17 graph. Check operator coverage, tensor shapes and output quality after export. |
| `assets` | The graph references external weights. Restore `reader.data` from the same revision and verify the packaged relative path on a clean install. |
| `update` | With the old version still installed, 700 MiB free falls short of 640 MiB for the new bundle plus 128 MiB scratch. Keep the working copy until validation succeeds. |
| `rollback` | Interrupt staging and simulate a post-activation load failure. Confirm the previous graph, weights, tokenizer, configuration and runtime restore together and pass an offline smoke test. |

To try other combinations, pass `-Plans` a hashtable keyed by both target names with imported manifests as values. Missing, mismatched and additional architectures block the fleet. The example performs no installation or rollback.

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

- **Model and rights:** match `SampleReader-1`. Check the exact revision and terms with the owner. Require separate affirmative decisions for intended use and bundling. If redistribution is unresolved, stop packaging.
- **Network:** require `bundled` delivery and `RequiresNetwork = $false`. Check setup, first launch and inference on a clean offline target. Include runtime dependencies and any activation step.
- **Assets and permission:** require `reader.onnx`, `reader.data`, `tokenizer.json`, `config.json`, `NOTICE` and `<target>/ReaderCPU-2.dll`. If `permission` fails, verify the normal app identity can read each packaged file without elevation. Check runtime loading separately.
- **Target and graph:** the fictional `ReaderCPU-2` profile accepts INT8 quantize/dequantize (`int8-qdq`) graphs at opset 17 or 18 on x64 and 17 on Arm64. Verify native dependencies, OS support, actual graph loading and expected output on each target.
- **Budgets:** require positive whole MiB for `FileMiB` (complete staged bundle) and `PeakMiB` (2048 MiB maximum on x64, 1536 MiB on Arm64). Measure startup and sustained peaks including weights, caches, working buffers and concurrent requests at the largest supported input. Repeat after changing model or workload.
- **Fallback:** require `manual` entry. Test the missing-model and failed-inference paths with synthetic text. Preserve the user's work and keep it local.

This checks declarations only. Additional asset names and extra manifest fields are ignored. A candidate still needs independent rights review and real target evidence for compatibility, resource use, quality, network behavior and fallback. The example runs no inference and makes no device placement or release claim.
