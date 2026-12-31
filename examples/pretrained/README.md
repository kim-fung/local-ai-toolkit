# Run pretrained ONNX models locally on Windows

**Experiment.** See [all examples](../README.md).

Classify drawings with MobileNetV2 or rank synthetic help articles with MiniLM. Both paths use the ONNX Runtime distributed with Windows ML. The model pack is separate from this checkout. The default examples use generated drawings and fictional notices. They never scan your documents or start a model service.

## 1. Check prerequisites

Use x64 PowerShell 7 on Windows and a reviewed checkout. Read the [runtime requirements](../windows-ml-smoke/README.md#local-prerequisites-and-limits) and [DLL pins](../ort-runtime.ps1). The runner requires the existing x64 .NET SDK 11.0.101, runtime and reference pack 11.0.1, cached Windows ML 2.5.96 and System.Numerics.Tensors 9.0.0. It checks the hashes of three copied DLLs. The .NET host, compiler, reference pack and shared runtime are trusted installed prerequisites checked for presence; the host can apply runtime roll-forward policy. No installation or restore occurs. `Compact` and `Compare` additionally require AVX2.

Run the offline guard checks first. They use temporary synthetic assets only. They do not fetch or execute models. For existing pinned artifacts, the [artifact doctor](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/artifact-doctor/README.md) can compare the app's declared preprocessing, companion order and actual graph ports before native loading.

```powershell
pwsh -NoProfile -File examples/pretrained/test.ps1
```

## 2. Select and review the assets

| Task | Contents | Bytes for an empty folder |
|---|---|---:|
| `Vision` (default) | MobileNetV2 FP32 plus 1,000 labels | 13,996,246 |
| `Retrieval` | MiniLM FP32 plus vocabulary | 90,636,722 |
| `Compact` | MiniLM quantized AVX2 plus vocabulary | 23,278,297 |
| `Compare` | Both MiniLM exports and one vocabulary | 113,683,511 |
| `All` (acquisition only) | Three graphs and two text assets | 127,679,757 |

To reuse an existing approved pack in the local sample cache, preview what is missing. No network call occurs:

```powershell
$assets = Join-Path $env:TEMP 'local-ai-toolkit/models'
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory $assets -Task Vision
```

The temporary example path is for an existing approved pack. For new acquisition use a private **persistent** directory outside the checkout and follow [preflight and cumulative authorization](acquisition.md). Review the [asset manifest](assets.json), permitted destinations, upstream terms, sizes and local retention. `-Download` requires separate consent and explicit prior spending. For an authorized machine check only, substitute a suitable path:

```powershell
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory 'C:\Evaluation\vision-grant-01' -Task Vision -Preflight
```

Omit `-Download` for preview. Unsupported switches including `-WhatIf` are rejected. For an authorized transfer the ledger charges each attempted file before the request. Use one trusted directory for a grant across retries, including failed transfers. Valid files survive a later failure. `-MaxBytes` is cumulative for attempted artifact bytes. Transport overhead, external spending and lost ledgers require independent accounting. Downloads contact the pinned public Hugging Face and GitHub origins and may follow HTTPS redirects to Hugging Face delivery hosts. No automatic retry, account token or terms acceptance is supplied.

## 3. Run locally

Only after granting permission for local execution, use the same `$assets` folder with one verified task. `run.ps1` has no acquisition logic. It checks the required pair or triplet, copies just those files to a new temporary directory, verifies the copies, checks the pinned DLLs and compiles the console app with the installed compiler. It removes temporary copies after normal or handled exit. The original pack remains available for reuse until you remove it or temporary storage expires.

```powershell
pwsh -NoProfile -File examples/pretrained/run.ps1 -Directory $assets -Task Vision -RunLocal
```

Look for the clock and ball in the top five. The stripes contain no animal; the classifier must still rank a class. See [preprocessing and interpretation](vision.md). With the corresponding assets staged, try:

```powershell
pwsh -NoProfile -File examples/pretrained/run.ps1 -Directory $assets -Task Retrieval -RunLocal
pwsh -NoProfile -File examples/pretrained/run.ps1 -Directory $assets -Task Compact -RunLocal
pwsh -NoProfile -File examples/pretrained/run.ps1 -Directory $assets -Task Compare -RunLocal
```

The [search walkthrough](retrieval.md) explains why the two exports require separate indexes. `Compare` reports drift and loads both sessions together; check available memory first. To run all four paths with a complete pack and AVX2, use `pwsh -NoProfile -File examples/pretrained/test.ps1 -RunLocal -Directory $assets`. No weights are needed for `run.ps1 -SelfTest -RunLocal`, which still uses the local compiler and cached assemblies.

### Try another synthetic input

With the approved files already staged, search the six built-in notices using a short English question on standard input:

```powershell
'Where should I leave my car to charge?' | pwsh -NoProfile -File examples/pretrained/run.ps1 -Directory $assets -Task Compact -RunLocal -Ask
```

Expect the parking notice first. You can substitute `Retrieval` for the FP32 graph. The runner reads one line in the [restricted tokenizer domain](retrieval.md#encoding-and-checks), returning the three closest notices. No relevance cutoff is assumed. Do not enter private text: shell history and terminal output can persist.

For another synthetic image, pass `-ImageFile 'C:\fixtures\sample.ppm'` with `Vision -RunLocal`. This intentionally accepts a single uncompressed P6 representation only: ASCII `P6`, `224 224`, `255` on three LF-terminated lines followed immediately by 150,528 RGB bytes. Use an approved local absolute file without links. The input is temporarily copied alongside the staged model and removed with the temporary run folder. Expect five ranked labels even for an unrecognizable image. No conversion of photos or upload occurs.

### Recovery

- A blocked run exits 2 for missing opt-in, missing assets or unsupported prerequisites. A failed evaluation or integrity check can exit 1. Check the stage and exit code before relying on results. A failed search must never trigger a transfer or an unapproved downgrade.
- For stale, mixed or damaged files, preserve the folder and start from an independently verified copy. After an interruption, ensure no process is writing, account for the attempted bytes and quarantine `.partial-*` files outside the pack before retrying with authorization. Do not delete shared caches. The manifest detects mismatches against a trusted checkout; it provides no independent signature.
- The script runs trusted native code. Use reviewed sources, a trusted local compiler, untampered caches and a private local temp volume. Do not share raw compiler diagnostics, which can contain local paths. The runner disables ORT telemetry after initialization. Network denial, traffic observation, hardware traces, provisioning and installed-app tests need separate scope. A local success cannot establish zero attempted egress or a hardware assignment.

## Provenance and limits

Checked 2026-12-21: [MobileNetV2 conversion](https://huggingface.co/onnxmodelzoo/mobilenetv2-12/tree/23a2a25eaaa6fcd61865414c8a1acf13dda66b7a), [label index](https://github.com/onnx/models/blob/c5cae0f1942c8d7727372c7b1f6b485aa39e4421/validated/vision/classification/synset.txt), [MiniLM exports and vocabulary](https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2/tree/1110a243fdf4706b3f48f1d95db1a4f5529b4d41). The two model cards identify Apache-2.0. The graphs matched published large-file SHA-256 metadata. Text files matched the upstream Git blob IDs before their file SHA-256 digests were recorded. Label provenance, tokenizer and training-data restrictions, runtime licensing and redistribution require [separate review](../../docs/dependency-notices.md). No weights, vocabulary or labels ship with this example or the plugin.
