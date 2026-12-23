# Switch a MiniLM export and its index together

**Experiment.** See [all examples](../README.md).

From the repository root, use `-Preview` for guidance without inspecting models or stores. The default action, Status, **reads local state** but writes nothing and needs no SDK or inference runtime. For an active pair it checks the pointer, pins, snapshot digests, index header, current catalog binding and paired manifest. Staged names are inventory. The portable controls exercise consent checks and synthetic bindings without a store.

```powershell
pwsh -NoProfile -File ./examples/model-lifecycle/run.ps1 -Preview
pwsh -NoProfile -File ./examples/model-lifecycle/test.ps1
pwsh -NoProfile -File ./examples/model-lifecycle/run.ps1 -Action Status  # with local read permission
```

`integrity=checked` applies only to the active pair. `previous` is history, not a promise of rollback. `rollbackBinding=none` means no previous revision; `stale` means its catalog or encoder contract changed and rollback will be rejected. `current` means only that both identifiers match. `rollbackValidation=unchecked` means Status did not inspect the previous payload, rows or hardware. A stale **active** pair still blocks Status (exit 2).

Use `-Action Validate -Model FP32` or `-Action Validate -Model Compact` with the same `-Store` to check the current revision's payload, catalog, rows and vectors. **Validate does not establish hardware eligibility.** It can succeed for Compact without AVX2. Activate, Rollback and Search each require AVX2 when targeting Compact.

## Local walkthrough

Use a fresh store and trusted local temporary storage. Both examples and their tests resolve stores and assets under `$env:TEMP/local-ai-toolkit` on Windows, even when `TMP` points elsewhere. Keep `TEMP` fixed across invocations. Portable non-Windows status uses the OS temporary directory. Allow space for both packs and temporary compilation. No acquisition, package changes or network access. Stop on any error.

* Stage, Validate, Activate and Rollback require Windows x64 PowerShell 7, SDK 11.0.101 and .NET 11.0.1 under `$env:ProgramFiles/dotnet`. They compile [Validate.cs](Validate.cs) with the current [Store.cs](../document-search/Store.cs), Search and Fixtures sources in fresh scratch space. No ONNX Runtime or inference is involved. Validate leaves both stores unchanged. Stage also needs the [verified export and vocabulary](../pretrained/assets.json) in `$env:TEMP/local-ai-toolkit/models` and a matching working index.
* Document builds, lifecycle Search and the full test require the [document-search prerequisites](../document-search/README.md), including cached runtime DLLs. The walkthrough uses both exports, so it checks `Compare`. For a single export, use `-Preview -Model FP32` or `-Preview -Model Compact` to get the matching check (`Retrieval` or `Compact`). Only that graph and `vocab.txt` are needed for Stage.

```powershell
# With read permission, require exit 0 for both exports before proceeding:
pwsh -NoProfile -File ./examples/artifact-doctor/run.ps1 -Task Compare -RunLocal
if ($LASTEXITCODE) { throw 'Stop: verify the fixed model pack first' }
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
& $pack -Store $store   # active FP32, previous Compact
& $pack -Store $store -Action Search -Probe 1 -RunLocal
```

If files are missing, follow [local staging and verification](../document-search/README.md#stage-and-verify-local-models). With write permission place approved `minilm.onnx`, `minilm-avx2.onnx` and `vocab.txt` directly in `$env:TEMP/local-ai-toolkit/models`. A custom verification directory is not used. `Build` replaces the document example's working index. Stage saves an independent copy **before** the next build. After rollback, lifecycle Search uses FP32 while document-search's working index remains Compact.

Search requires `-RunLocal` and rejects `-Model` and `-Apply`. Choose a numbered synthetic probe (1–72, default 1). Both leases stay held through hybrid scoring, so concurrent switches and catalog changes must wait or retry. Search validates the active pair against the current catalog, copies the pair and catalog into fresh temporary storage, rechecks them and runs the linked document-search code there. That code validates the rows and vectors before ranking. Scratch files are removed on normal exit. Status and Validate never invoke inference.

Under that shared `local-ai-toolkit` folder, `packs-<store>` holds immutable revisions named by export, encoder contract and catalog SHA-256. `pair.json` binds the graph and vocabulary pins, encoder source, runtime, pooling, normalization, lexical scheme, catalog and index digest. Equal vector width never allows cross-export reuse. The two exports share the upstream repository revision. The document store `documents-<store>` retains sole authority over its catalog.

Stage checks each source and copied asset with `assets.ps1`. Before staging or switching, and on Validate, both leases stay held while `Store.Read` checks copies of the current catalog and candidate index. It verifies canonical serialization, schema, model contract, fixture corpus, current permissions, exact allowed chunks and revisions, and finite unit vectors of width 384. A failed check leaves the pointer unchanged. Stage publishes the completed directory by rename. Switches replace one checksummed active/previous pointer. Rollback swaps the two IDs. An edit, deletion or revocation makes stale pairs unusable, including the previous pair. Rebuild, stage and activate a fresh pair; rebuild the fallback against the same catalog before relying on it. No automatic fallback. A blocked operation exits 2.

## Exercise failures

With permission to compile and write disposable fixtures, run this offline regression first. It needs the Windows SDK/runtime prerequisites listed above, not model files or ORT. It uses a private copy of the scripts with synthetic pins, tiny stand-in files and unit vectors. It revokes `Z-copy`, rebuilds and activates a new FP32 revision, checks stale rollback status and requires an unchanged pointer after rejection. It does not test inference.

```powershell
pwsh -NoProfile -File ./examples/model-lifecycle/test-synthetic.ps1 -Apply -RunLocal
```

Only with permission for **both real exports** and their verified local prerequisites:

```powershell
pwsh -NoProfile -File ./examples/model-lifecycle/test.ps1 -Apply -RunLocal
```

This builds both indexes in disposable stores with a separate `TMP`, then runs FP32 → Compact → FP32 searches while holding the working Compact index open exclusively. It checks that revocation blocks Search before scoring. It recomputes checksums after corrupting rows, schema, contract, corpus and vectors, and exercises contention, mixed copies, pointer and vocabulary drift and `-SimulateFailure` before publication. Cleanup removes only generated test stores and scratch space.

The failure control simulates a thrown error. Power loss remains untested. Interrupted writes can leave unrecognized entries that block the store; inspect it and repeat with a fresh name. No pruning or secure deletion is performed. Old copies may retain revoked synthetic rows. Use fictional data only. Checksums assume trusted local writers and a current, trusted catalog; they cannot detect coordinated replacement or restoration of all state.
