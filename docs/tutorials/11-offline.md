# 11. Preflight an offline package for two architectures

Act as the release owner for a fictional text reader. The [deployment preflight](../../examples/deployment-preflight/README.md) reads synthetic manifests, not your machine. Run each line separately and inspect `$LASTEXITCODE` immediately.

**Checked — model-free, two deliberate refusals:**

```powershell
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1
pwsh -NoProfile -File examples/deployment-preflight/preflight.ps1 -Scenario long-context
pwsh -NoProfile -File examples/deployment-preflight/fleet.ps1 -Scenario failed-update
pwsh -NoProfile -File examples/deployment-preflight/fleet.ps1
```

1. Compare the first two cases. Both packages are 640 MiB. Compact peaks at 1536 MiB and is a candidate (0); long context peaks at 3072 MiB and is memory-blocked (2). Reducing download size alone won't fix that failure.
2. Hold the failed update (2) even though x64 passes. For Arm64, restore the reviewed graph and `reader.data`, reserve 768 MiB for staging plus scratch and retain the previous working set for rollback. The last command uses the original good declarations (0), not a repaired installation.
3. **Exercise for your release:** inventory the graph, weights, tokenizer, config, runtime and notices per architecture. Obtain bundling rights separately from usage rights. On approved offline targets, check first launch, inference, interrupted update and whole-set rollback. Keep manual entry available on load failure.

A candidate is permission to schedule review, not to ship. `./winai package` concerns repository distribution, not bundling an application's model. See [target qualification](../target-qualification.md).
