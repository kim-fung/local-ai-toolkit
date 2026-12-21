# Switch a MiniLM export and its index together

From the repository root, check status with PowerShell 7. Status and Validate are read-only. An empty store needs no runtime, assets or setup. The portable controls use separate PowerShell processes and check that missing consent leaves no state.

```powershell
pwsh -NoProfile -File ./examples/model-lifecycle/run.ps1
pwsh -NoProfile -File ./examples/model-lifecycle/test.ps1
```

## Local walkthrough

Use a fresh store, a trusted local temporary volume and the [document-search prerequisites](../document-search/README.md) including Windows x64, AVX2 for Compact, cached runtime and [verified exports](../pretrained/assets.json) in `$env:TEMP/windows-local-ai/models`. Allow space for both copies and temporary compilation. No acquisition, package changes or network access. Stop on any error.

```powershell
$store = 'switch1'
$build = './examples/document-search/run.ps1'
$pack = './examples/model-lifecycle/run.ps1'
& $build -Store $store -RunLocal -Action Init -Model FP32
& $pack -Store $store -Action Stage -Model FP32 -Apply
& $pack -Store $store -Action Validate -Model FP32
& $pack -Store $store -Action Activate -Model FP32 -Apply
& $pack -Store $store -Action Search -Probe 1 -RunLocal
& $build -Store $store -RunLocal -Action Build -Model Compact
& $pack -Store $store -Action Stage -Model Compact -Apply
& $pack -Store $store -Action Activate -Model Compact -Apply
& $pack -Store $store -Action Search -Probe 1 -RunLocal
& $pack -Store $store -Action Rollback -Apply
& $pack -Store $store   # validated and active FP32, previous Compact
& $pack -Store $store -Action Search -Probe 1 -RunLocal
```

`Build` replaces the document example's working index. Stage saves an independent copy **before** the next build. After rollback, lifecycle Search uses FP32 while document-search's working index remains Compact.

Search requires `-RunLocal` and rejects `-Model` and `-Apply`. Choose a numbered synthetic probe (1–72, default 1). Both leases stay held through hybrid scoring, so concurrent switches and catalog changes must wait or retry. Search validates the active pair against the current catalog, copies the pair and catalog into fresh temporary storage, rechecks them and runs the linked document-search code there. That code validates the rows and vectors before ranking. Scratch files are removed on normal exit. Status and Validate never invoke inference.

Under the OS temp directory's `opencode` folder, `packs-<store>` holds immutable revisions named by export, encoder contract and catalog SHA-256. `pair.json` binds the graph and vocabulary pins, encoder source, runtime, pooling, normalization, lexical scheme, catalog and index digest. Equal vector width never allows cross-export reuse. The two exports share the upstream repository revision. The document store `documents-<store>` retains sole authority over its catalog. Use the same local temp directory for both tools.

Stage checks each source and copied asset with `assets.ps1`, verifies the index and publishes the completed directory by rename. Switches revalidate the target under both exclusive leases, then replace one checksummed active/previous pointer. Status validates the active revision only; staged names are inventory. Rollback swaps the two IDs. An edit, deletion or revocation makes stale pairs unusable, including the previous pair. Rebuild, stage and activate a fresh pair; rebuild the fallback against the same catalog before relying on it. No automatic fallback. A blocked operation exits 2.

## Exercise failures

```powershell
pwsh -NoProfile -File ./examples/model-lifecycle/test.ps1 -Apply -RunLocal
```

This builds both real indexes in disposable stores and runs FP32 → Compact → FP32 searches while holding the working Compact index open exclusively. It checks that revocation blocks Search before scoring. It also exercises contention, cross-export copies, pointer and vocabulary drift and `-SimulateFailure` before publication. Cleanup removes only the generated test stores. The failure control tests a thrown error, not power loss. Interrupted writes can leave unrecognized entries that block the store; inspect it and repeat with a fresh name. No pruning or secure deletion is performed. Old copies may retain revoked synthetic rows. Use fictional data only. Checksums assume trusted local writers and a current, trusted catalog; they cannot detect coordinated replacement or restoration of all state.
