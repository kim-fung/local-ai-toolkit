# Offline MiniLM retrieval

`Retrieval.Run(session, vocabulary)` builds an in-memory index of six fictional workplace notices and tests five separately written questions. The launcher owns the session and must verify both assets against the pinned hashes before loading: FP32 `onnx/model.onnx` and `vocab.txt` from [sentence-transformers/all-MiniLM-L6-v2, revision 1110a243fdf4706b3f48f1d95db1a4f5529b4d41](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2/tree/1110a243fdf4706b3f48f1d95db1a4f5529b4d41). Preserve all 30,522 vocabulary lines in order, without line endings. Port checks and vocabulary spot checks alone cannot establish identity.

Use only the built-in synthetic data and a local session. Do not supply private text, connect a network service or persist vectors. `TimingProbe` checks the session and prepares the vocabulary once before measuring repeated tokenization, inference and pooling. Its input is the first question below. The loader verifies literal token IDs for that question and the car question, including `rec`, `##har`, `##ge`, punctuation and special tokens.

`Compact` uses `onnx/model_quint8_avx2.onnx` from the same revision and shares only the vocabulary. It requires AVX2. `Compare` loads both sessions and separately encodes six notices and five questions in each. It reports minimum cosine across 11 corresponding vector pairs, maximum absolute change across 30 query-to-document similarities and each winner's margin over second place. These are descriptive measurements, without a deployment tolerance. Rebuild the index when switching exports; matching five winners is insufficient evidence of interchangeable embedding spaces.

## Expectations fixed before inference

| Question | Required semantic top-1 | Expected lexical top-1 |
| --- | --- | --- |
| How do I reset a forgotten password? | login | login |
| Where can I recharge my electric car? | parking | parking |
| Paper is stuck inside my printer. How can I clear it? | print | print |
| How do I get paid back for a work trip? | expenses | badge |
| How can I book a meeting space? | rooms | rooms |

Only the notices enter the index. The sixth notice covers replacing a building badge. Lexical search counts distinct lowercase alphanumeric words shared with the question, including common words. The badge notice shares both `for` and `a` with the travel question. Semantic search ranks by dot product of unit vectors. Both sort ties by ascending ordinal document ID. The example prints both winners per question and totals; it requires semantic 5/5 and checks the lexical 4/5 baseline. These are test expectations. The small fixture cannot establish general accuracy, superiority over other search methods or whether similar text occurred in pretraining.

Each question starts with access to all notices. The test then revokes the labeled notice while retaining its vector, filters before scoring, and checks the entire remaining semantic ranking. It rolls back to lexical search with the same reduced permissions and checks the entire lexical ranking too. Production rollback would also stop using the model and discard its index. This simulation covers neither secure erasure nor permission synchronization, cached responses, persistent indexes or concurrent changes.

## Encoding and checks

- The uncased WordPiece subset accepts ASCII letters, digits, ordinary spaces and `.,?!'-` only. It lowercases, splits punctuation individually and greedily matches the longest vocabulary prefix, using `##` for continuations. It rejects brackets to exclude literal special tokens. Empty or punctuation-only input, unknown pieces, words over 100 characters, text over 4,096 characters and sequences exceeding 256 tokens including `[CLS]` and `[SEP]` fail. No silent truncation or `[UNK]` substitution occurs.
- One sentence per call uses dynamic Int64 `[1, tokens]` inputs: `input_ids`, all-one `attention_mask` and all-zero `token_type_ids`. No padding is needed. The FP32 `last_hidden_state` must be `[1, tokens, 384]`. Mean pooling includes both special tokens and excludes masked rows. L2 normalization follows pooling. Nonfinite values, degenerate vectors, contract violations and failed expectations throw.
- `Retrieval.SelfTest()` uses a tiny synthetic vocabulary and artificial states without a native session. It checks token boundaries, continuation pieces, rejection paths, masking, normalization, lexical winners, ties and denied access. Only a launcher run with verified assets can test the actual graph and semantic rankings.
