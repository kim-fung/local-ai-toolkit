# Compare local model candidates

Start with the task and keep a working implementation as the baseline. These commands read a [versioned snapshot](../models/catalog/catalog.json), not a live provider catalog. They do not inspect your machine, contact endpoints, accept terms, fetch weights or run inference.

```powershell
./winai models search --task text
./winai models recommend --task chat --memory 8GB
./winai models info --model minilm
./winai models recommend --task embeddings --memory 8GB --architecture x64 --offline
./winai providers --task speech
./winai runtime list --json
./winai compare --model qwen2.5-0.5b --other smollm2-135m
```

Use the first column of `search` as the ID. Tasks: `text` (alias `chat`), `embeddings`, `classification` (images), `captioning`, `ocr`, `detection`, `speech` (transcription), `tts`, `translation`, `rerank`. Some rows describe a system capability, container or changing alias rather than downloadable weights. Hosted examples identify candidates only; they are not instructions to send data to a service.

The same queries work directly, for example:

```powershell
pwsh -NoProfile -File tools/catalog.ps1 -Action recommend -Task text -Provider 'Foundry Local' -Memory 8GB -Architecture Arm64 -Offline
```

`-Provider` restricts results to the named review route, not a verified compatibility matrix. No match means no recorded route, not a reason to switch. See [provider checks](providers.md) for other engines. `-Offline` adds a disconnected first-use check to the decision, not a claim that an entry works offline. Stage approved assets, native dependencies, language packs and licenses first. Disable remote fallback and test under the deployed account.

## Which runtime should I check?

`./winai runtime list` groups the snapshot by review route. Each group suggests a prerequisite to check and lists model IDs, tasks and prior evidence. Follow up with `./winai models info --model ID` for the specific export and caveats. Keep your current engine if it works. An absent route means no entry in this snapshot, not incompatibility.

`--json` returns one `winai-runtime-1` object with `catalog`, `reviewed`, `readiness: unknown` and `routes[]`. Read `route`, `check` and `examples[]` together. An example's `evidence`, `architecture` and `report` refer to a previous fixture, **not** a test of every suggested runtime. `quality: failed` preserves a known failure; `not assessed here` does not imply a pass. No check probes installed software, devices or services.

## Check an existing graph offline

`./winai models list --json` lists the five [manifest pins](../examples/pretrained/assets.json), **not** installed models. Only rows with a non-null `model` accept a single-file check. `minilm` means the FP32 export, not Compact. `mobilenetv2` means the version 12 graph, not the label file. Catalog entries without these pins remain unverified, even when they have prior test results.

```powershell
./winai models verify --model minilm --path 'C:\fixtures\models\minilm.onnx' --json
./winai models verify --model mobilenetv2 --path 'C:\fixtures\models\mobilenetv2-12.onnx'
```

Supply only a file you are authorized to read. The check compares length and SHA-256, not the filename. It never searches caches, downloads or executes a graph. For recovery and multi-file checks including vocabulary or labels, see the [CLI guide](cli.md).

To inspect **only the five named pins** in an approved local folder, use `./winai models status --directory 'C:\fixtures\models' --json`. This is a separate opt-in file read, not a catalog query. A missing `vocab.txt` blocks both search and Compact, but not vision. The complete set is 127,679,757 bytes counting the vocabulary once. That is neither free space nor peak memory. Matching all five files still leaves runtime readiness unknown.

## Read the evidence

`--task search` and `--task knowledge` select embeddings for retrieval. A composed answer needs its own quality check. `--task vision` selects image classification; choose `captioning` for descriptions. `--task summarize` and `--task extraction` select text candidates; prefer deterministic extraction when fields are structured. `--task transcription` selects speech candidates. `./winai models info --model whisper-tiny-en` describes a synthetic CPU speech check, not a general transcription benchmark.

- **Documented-only** means the cited source identifies the model or operation. The proposed route still needs validation. Resolve aliases to an exact revision and verify the export, configuration, preprocessing and license before use. A license label does not establish redistribution rights.
- **Tested** refers only to the recorded synthetic runs with matching artifacts: [pinned graphs](../examples/pretrained/assets.json), [streamed GGUF](../examples/chat-console/README.md), [four-billion-parameter trial](../examples/larger-model/README.md) and [caption example](../examples/local-caption/README.md). A row can be tested and still fail its quality threshold. It says nothing about other architectures, production quality, offline installation or accelerator placement. `-Architecture` accepts x64, Arm64 or x86 and flags missing target evidence.
- **Storage** counts the named graph or selected files (not bundled), not installed footprint. Budget separately for dependencies, staging and rollback. For example, the MiniLM graph alone is 90,405,214 bytes; that figure excludes its vocabulary.
- **Estimated** FP16 weight bytes use the rounded parameter scale in a model name times two bytes per parameter. This hypothetical comparison is independent of export precision. It excludes caches, activations, buffers and runtime overhead. `-Memory 8GB` means 8,000,000,000 bytes. Measure peak host and device memory separately at the intended context length and concurrency. Unknown is not zero.

`recommend` prioritizes relevant prior tests, demotes over-budget FP16 scenarios and puts recorded failed quality gates last. Ties use ID order. It does not predict performance or exclude an unknown. Compare task quality and latency on the same fixtures and retain the existing fallback.

## Maintain the snapshot

Keep IDs stable. Bump `version` for content changes and `schemaVersion` for incompatible structure. Record the review date, source, license caveat and exact file scope; use revision links for byte counts. Microsoft Learn pages describe the reviewed examples and can change. Recheck them before relying on a provider alias. Add an architecture and test report only for a run with matching artifacts. Run `pwsh -NoProfile -File tools/test-catalog.ps1` to check metadata and command behavior without model access.
