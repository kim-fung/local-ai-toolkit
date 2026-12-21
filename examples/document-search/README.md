# Offline document search (.NET 11)

Compare search methods on fictional campus notices, then try updating an index across processes. Only generated inputs and numbered queries are accepted. Keep personal data out of this example.

## Run from the repository root

Windows x64 PowerShell 7, SDK 11.0.101, runtime 11.0.1 and the cached DLLs pinned by [ort-runtime.ps1](../ort-runtime.ps1) are required even for the model-free controls. The launcher compiles C# with the shared [Retrieval.cs](../pretrained/Retrieval.cs) source. No restore, acquisition or remote inference. Without `-RunLocal` the launcher exits 2.

```powershell
$run = './examples/document-search/run.ps1'
& $run -RunLocal -Action SelfTest
pwsh -NoProfile -File ./examples/document-search/test.ps1 -RunLocal
```

For actual inference, use only the already staged `$env:TEMP/windows-local-ai/models` pack. See the [asset manifest and terms](../pretrained/assets.json). The launcher checks the selected graph and `vocab.txt` before and after copying. Compact requires AVX2. Both request CPU EP with ORT 1.28.3 and disable ORT telemetry; no provider placement trace. The cached managed assembly produces Roslyn warning CS1701 (System.Runtime 8 versus 11) here.

```powershell
& $run -RunLocal -Action Evaluate -Model FP32
& $run -RunLocal -Action Evaluate -Model Compact
pwsh -NoProfile -File ./examples/document-search/test.ps1 -RunLocal -BothModels
```

`Evaluate` and `SelfTest` use temporary stores, independent of the demo below. Each evaluation builds and reloads the snapshot, measures retrieval, then exercises stale-index refusal, edits, deletion, revocation, rebuild and lexical rollback. `test.ps1` verifies persistence across separate invocations; `-BothModels` adds an actual export mismatch check. Temporary compilation and test directories are removed on normal exit.

## Try a persistent store

```powershell
$run = './examples/document-search/run.ps1'
$opts = @{ RunLocal = $true; Store = 'campus1' }
& $run @opts -Action Init -Model FP32
& $run @opts -Action Search -Model FP32 -Method Semantic -Probe 1
& $run @opts -Action Update -Id Cedar-01
& $run @opts -Action Delete -Id Pine-10
& $run @opts -Action Revoke -Id Z-copy
& $run @opts -Action Search -Model FP32 -Probe 1  # expected refusal: stale index
& $run @opts -Action Build -Model Compact
& $run @opts -Action Search -Model Compact -Method Hybrid -Probe 1
& $run @opts -Action Rollback
& $run @opts -Action Search -Probe 61
```

Use a fresh store name for each walkthrough. Omit `-Model` for a lexical-only store. Search must use the indexed model; MiniLM defaults to hybrid and also supports `-Method Lexical` or `Semantic`. Probes 1–60 are positives, 61–72 negatives. Results include document ID, revision, zero-based sentence part, score and excerpt. At most five hits clear the display filter; an empty result prints `abstain`.

* `Init` creates `$env:TEMP/windows-local-ai/documents-<Store>` once. This scratch space persists between calls until removed or cleared by the OS. An exclusive lease covers each invocation. Keep the directory private and trusted. Only discard your own synthetic store when finished.
* The catalog records canonical IDs, revisions and access states. One update replaces a notice with a fictional relocation message at revision 2. Delete and revoke are terminal tombstones. The duplicate `Z-copy` shares `Birch-00`'s identity, including all changes. Mutations commit the catalog first. Until a rebuild, the prior snapshot remains on disk and every search refuses it.
* `Build` reconstructs the entire allowed corpus and replaces the single snapshot via a flushed sibling file and rename. `Rollback` rebuilds lexical search from current permissions without opening a model or restoring an earlier catalog. Rebuilding with another export also requires explicit `Build`.
* Loading checks file checksums, catalog identity, exact allowed chunks and revisions, schema and model contract, vector width and unit norm. MiniLM identity includes graph, vocabulary and linked encoder source hashes, runtime and pooling. Missing or incompatible state blocks search. A damaged index can be rebuilt from an intact catalog. Checksums detect accidents; they cannot authenticate storage or prevent replay of both files. No secure erasure, crash recovery service, multi-user authorization or real-data support.

## Frozen evaluation

[Fixtures.cs](Fixtures.cs) fixed labels and thresholds before scoring. Six sites × 20 topics plus one exact copy yield 121 sources, 120 unique documents and 240 sentence chunks with repeated site headings. Three sites per paraphrase give 60 single-answer probes from 20 templates; 12 additional probes have no relevant document. Queries never enter the index. Repeated templates and shared site names limit generalization.

Lexical uses binary word-set cosine. Semantic uses normalized 384-dimensional MiniLM vectors from the shared restricted English WordPiece and masked mean pooling implementation. Hybrid averages the two chunk scores. Each document takes its best chunk; ties use ordinal ID then part. Recall@k and full-list mean reciprocal rank use all positives before thresholding. A top score below 0.25 lexical, 0.45 semantic or 0.35 hybrid causes abstention. These illustrative cutoffs are uncalibrated.

Observed locally with the staged exports:

| Method | Recall@1 | @5 | @10 | MRR | Positive abstentions /60 | Accepted correct first /60 | Negative false accepts /12 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Lexical | .3000 | .4500 | .6667 | .3980 | 6 | 18 | 5 |
| FP32 semantic | .9167 | 1 | 1 | .9583 | 0 | 55 | 7 |
| FP32 hybrid | .8500 | .9500 | 1 | .9028 | 1 | 50 | 6 |
| Compact semantic | .9000 | 1 | 1 | .9500 | 0 | 54 | 7 |
| Compact hybrid | .8333 | .9500 | 1 | .8972 | 1 | 49 | 6 |
