# 14. Decide whether a question-answering feature can ship

Use two independent tests. A correct notice can still produce an invented answer, and a fluent answer can hide a retrieval miss.

**Checked — previews only:**

```powershell
./winai evaluate retrieval
./winai evaluate generation -Model Medium
```

1. Before looking at scores, decide how to handle missing evidence. For this exercise, reject any unsupported commitment. Read the [retrieval protocol](../../examples/retrieval-quality/README.md) and [generation answer key](../../examples/generation-quality/Corpus.cs). Don't tune on the final cases.
2. If all pinned inputs are present and compilation and inference are approved separately, append `-RunLocal` to one preview at a time. Record top-1 hits on answerable queries **and** false accepts on unsupported ones. Retrieval exit 0 means the experiment finished, not that it qualified.
3. For [generation](../../examples/generation-quality/README.md), require eight passes, including `UNKNOWN` when the note doesn't support an answer. Separate forbidden claims from formatting mismatches. A failed quality gate returns 1. Don't retry until a lucky answer appears.

**Example evidence:** both hybrid retrieval variants hit 57/64 answerable top results but accepted 14/16 (FP32) and 13/16 (Compact) unsupported details. Medium passed 4/8 generation cases. **Decision: hold automated answers.** Offer source review or manual entry. These suites use different fixtures; don't multiply their scores into an end-to-end accuracy estimate.
