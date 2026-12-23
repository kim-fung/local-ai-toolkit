# Local document search

**Experiment.** See [all examples](../README.md).

Run from the repository root with an existing Node runtime (tested with v26.15.1). Use synthetic queries only. No install, model, network, telemetry, folder scan or UI is involved.

```powershell
node examples/local-search/search.cjs guest solar panel
node examples/local-search/search.cjs crew memo
node examples/local-search/search.cjs guest sunlight
node examples/local-search/search.test.cjs
```

Each invocation generates a fresh corpus. The optional reader defaults to `guest` and the query to `solar panel`. Each line of JSON reports one search in time order. For the first command expect:

| Stage | Ranked IDs | What changed |
|---|---|---|
| baseline | manual, log, memo, plan | Load the original v1 index. |
| updated | manual, guide, plan | Edit plan, add guide and rebuild as v2. Then delete log and revoke guest access to memo before querying. |
| rollback | manual | Reload v1. Its plan revision is stale and guide is absent. Current deletion and permissions still apply. |

`crew memo` still finds memo in all three stages. `guest sunlight` returns three empty lists: these are sparse **lexical** vectors. Lowercase ASCII letters and digits form terms. V1 uses term presence; v2 counts repetitions. Each snapshot selects its own query encoder. Cosine similarity ranks positive matches, breaking ties by ID. There is no semantic inference, synonym expansion, stemming or multilingual tokenizer. Search scans every row. Invalid readers, empty token sequences and storage failures exit nonzero.

## Optional tiny semantic comparison

```powershell
node examples/local-search/semantic.cjs guest auto maintenance
node examples/local-search/semantic.cjs guest cycle maintenance
node examples/local-search/semantic.cjs guest repair
node examples/local-search/semantic.cjs crew automobile
node examples/local-search/semantic.cjs guest ocean
node examples/local-search/semantic.cjs guest auto tune
node examples/local-search/semantic.test.cjs
```

This in-memory demo counts how often each word appears under each label in eight separate synthetic training contexts. It sums those association vectors for distinct known words and uses the same cosine ranking and current access checks as lexical search. The held-out phrases `auto maintenance` and `cycle maintenance` combine familiar words. At baseline they rank **Car repair** and **Bike repair** first respectively (score ≈1), with zero lexical matches across the corpus.

Both paths lose Bike repair after deletion and hide Car repair from guests after revocation, including on rollback. Try `repair` to see both checks. The second fit adds one context for `automobile`; only the updated pair recognizes it. Each semantic index requires the matching encoder version and exact training samples. Rollback switches both together.

Unknown words contribute nothing: `ocean` returns no hits, while `auto tune` incorrectly suggests car documents for an audio request. The hand-labelled vocabulary illustrates associations only. These cases provide no evidence of broader language understanding or generalization.

## Lexical CLI storage and boundaries

The CLI writes separate JSON snapshots under a unique OS temporary directory and reads them back for each search. Use a local temporary volume. The current in-memory document map supplies text, revisions and reader lists independently of the index. Missing documents, changed revisions and denied readers are excluded before scoring. Real systems need authenticated identities, durable current permissions and unique revisions that survive restores and ID reuse. The reader argument here only simulates identity.

Deletion removes the live document. Both snapshots deliberately retain stale terms until cleanup to exercise rollback. Earlier terminal output remains visible. The CLI removes its temporary directory on normal completion or handled failure; abrupt termination can leave files behind. This demonstrates retrieval filtering, with no secure erasure, concurrent updates, crash recovery or protection against tampered files. Restart the example to rebuild both snapshots.
