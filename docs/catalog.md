# Compare local model candidates

Start with the task and keep a working implementation as the baseline. These commands read a [versioned snapshot](../models/catalog/catalog.json), not a live provider catalog. They do not inspect your machine, contact endpoints, accept terms, fetch weights or run inference.

```powershell
./lait models search --task text
./lait models recommend --task chat --memory 8GB
./lait models info --model minilm
./lait models recommend --task embeddings --memory 8GB --architecture x64 --offline
./lait providers --task speech
./lait runtime list --json
./lait compare --model qwen2.5-0.5b --other smollm2-135m
```

Use the first column of `search` as the ID. Tasks: `text` (alias `chat`), `embeddings`, `classification` (images), `captioning`, `ocr`, `detection`, `speech` (transcription), `tts`, `translation`, `rerank`. Some rows describe a system capability, container or changing alias rather than downloadable weights. Hosted examples identify candidates only; they are not instructions to send data to a service.

The same queries work directly, for example:

```powershell
pwsh -NoProfile -File tools/catalog.ps1 -Action recommend -Task text -Provider 'Foundry Local' -Memory 8GB -Architecture Arm64 -Offline
```

`-Provider` restricts results to the named review route, not a verified compatibility matrix. No match means no recorded route, not a reason to switch. See [provider checks](providers.md) for other engines. `-Offline` adds a disconnected first-use check to the decision, not a claim that an entry works offline. Stage approved assets, native dependencies, language packs and licenses first. Disable remote fallback and test under the deployed account.

## Which runtime should I check?

`./lait runtime list` groups the snapshot by review route. Each group suggests a prerequisite to check and lists model IDs, tasks and prior evidence. Follow up with `./lait models info --model ID` for the specific export and caveats. Keep your current engine if it works. An absent route means no entry in this snapshot, not incompatibility.

For [Foundry Local SDK 2.5.0](foundry-build.md), in-process hosting does not prove zero-network startup. The offline check stopped before manager creation. Cached inference and silent initialization are different requirements.

`--json` returns one `lait-runtime-1` object with `catalog`, `reviewed`, `readiness: unknown` and `routes[]`. Read `route`, `check` and `examples[]` together. An example's `evidence`, `architecture` and `report` refer to a previous fixture, **not** a test of every suggested runtime. `quality: failed` preserves a known failure; `not assessed here` does not imply a pass. No check probes installed software, devices or services.

## Check an existing graph offline

`./lait models list --json` lists the five [manifest pins](../examples/pretrained/assets.json), **not** installed models. Only rows with a non-null `model` accept a single-file check. `minilm` selects FP32, `compact` selects `minilm-avx2.onnx`, and `mobilenetv2` selects the version 12 graph. `compact` is a file verification ID, not a separate recommendation. Verify the vocabulary separately and check AVX2 on your target. Catalog entries without pins remain unverified, even when they have prior test results.

```powershell
./lait models verify --model minilm --path 'C:\fixtures\models\minilm.onnx' --json
./lait models verify --model mobilenetv2 --path 'C:\fixtures\models\mobilenetv2-12.onnx'
```

Supply only a file you are authorized to read. The check compares length and SHA-256, not the filename. It never searches caches, downloads or executes a graph. For recovery and multi-file checks including vocabulary or labels, see the [CLI guide](cli.md).

To inspect **only the five named pins** in an approved local folder, use `./lait models status --directory 'C:\fixtures\models' --json`. This is a separate opt-in file read, not a catalog query. A missing `vocab.txt` blocks both search and Compact, but not vision. The complete set is 127,679,757 bytes counting the vocabulary once. That is neither free space nor peak memory. Matching all five files still leaves runtime readiness unknown.

## Read the evidence

`--task search` and `--task knowledge` select embeddings for retrieval. A composed answer needs its own quality check. `--task vision` selects image classification; choose `captioning` for descriptions. `--task summarize` and `--task extraction` select text candidates; prefer deterministic extraction when fields are structured. `--task transcription` selects speech candidates. `./lait models info --model whisper-tiny-en` describes a synthetic CPU speech check, not a general transcription benchmark.

- **Documented-only** means the cited source identifies the model or operation. The proposed route still needs validation. Resolve aliases to an exact revision and verify the export, configuration, preprocessing and license before use. A license label does not establish redistribution rights.
- **Tested** refers only to the recorded synthetic runs with matching artifacts: [pinned graphs](../examples/pretrained/assets.json), [streamed GGUF](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/chat-console/README.md), [four-billion-parameter trial](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/larger-model/README.md) and [caption example](../examples/local-caption/README.md). A row can be tested and still fail its quality threshold. It says nothing about other architectures, production quality, offline installation or accelerator placement. `-Architecture` accepts x64, Arm64 or x86 and flags missing target evidence.
- **Storage** counts the named graph or selected files (not bundled), not installed footprint. Budget separately for dependencies, staging and rollback. For example, the MiniLM graph alone is 90,405,214 bytes; that figure excludes its vocabulary. Storage is unknown for `qwen2.5-0.5b`, `smollm2-135m` and `vit-gpt2` because the repository lacks a complete file inventory with sizes for those exports. Verify the required files at the pinned revision before planning a transfer.
- **Estimated** FP16 weight bytes use the rounded parameter scale in a model name times two bytes per parameter. This hypothetical comparison is independent of export precision. It excludes caches, activations, buffers and runtime overhead. `-Memory 8GB` means 8,000,000,000 bytes. Measure peak host and device memory separately at the intended context length and concurrency. Unknown is not zero.

`recommend` lists candidates with **unknown** availability first, then those **unavailable as-is** (for example, SmolLM2 lacks `genai_config.json` for the proposed route), then prior quality failures. Ties use ID order. `availability` describes the catalog evidence, not an installation check. A matching architecture does not promote a smoke test. An FP16 estimate is neither an upper nor a lower bound on peak RAM for the actual export, so it does not change the order. For example, the Qwen3 Q4 file is 2,497,280,256 bytes and the FP16 scenario is 8,000,000,000 bytes. Neither proves whether it runs within 4 GB.

This is a review list, not an automatic fallback sequence. If the selected provider has only failed or incomplete examples, keep the incumbent and resolve the specific issue before considering a change.

## Maintain the snapshot

Keep IDs stable. Bump `version` for content changes and `schemaVersion` for incompatible structure. Snapshot schema 2 requires `evidence`, `quality` and `availability` on every row. Only tested rows may record a failure and must include the fixture architecture and report. No value asserts a quality pass. The runtime guide can still read documentation-only schema 1 snapshots, but rejects legacy tests without explicit outcomes. The CLI response schema remains `lait-runtime-1`.

Record the review date, source, license caveat and exact file scope; use revision links for byte counts. Microsoft Learn pages describe the reviewed examples and can change. Recheck them before relying on a provider alias. Run `pwsh -NoProfile -File tools/test-catalog.ps1` to check metadata and command behavior without model access.
