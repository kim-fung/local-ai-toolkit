# Artifact doctor

**Experiment.** See [all examples](../README.md).

Check the [pretrained examples](../pretrained/) before loading a model. Run from the repository root in PowerShell 7. The default test uses in-memory fixtures. Real checks require Windows and explicit opt-in; they read only the selected pinned files in `$env:TEMP/local-ai-toolkit/models`. No downloads, runtime session, inference, temporary copies or input data.

```powershell
./examples/artifact-doctor/test.ps1
./examples/artifact-doctor/run.ps1 -RunLocal -Task Vision
./examples/artifact-doctor/run.ps1 -RunLocal -Task Compare
./examples/artifact-doctor/test.ps1 -RunLocal  # all four profiles
```

`Vision` checks MobileNetV2 and the 1,000 ImageNet labels. `Retrieval` and `Compact` check the FP32 and AVX2 MiniLM exports respectively against the same 30,522-token uncased vocabulary. `Compare` requires both distinct exports and checks each against the shared port contract. Matching shapes alone cannot distinguish these exports. The [existing manifest](../pretrained/assets.json) pins each file's size and SHA-256, including the exact companion ordering.

## Diagnose an app configuration

`-App` overrides fields from [contract.ps1](contract.ps1). Use exact filenames, entry count, preprocessing description and arrays of `name:type[axes]` signatures. Port order is immaterial. Incorrect declarations fail before any staged file is opened, even without `-RunLocal`:

```powershell
./examples/artifact-doctor/run.ps1 -Task Vision -App @{Preprocess='BGR'}
./examples/artifact-doctor/run.ps1 -Task Retrieval -App @{Outputs='last_hidden_state:float32[batch_size,sequence_length,768]'}
./examples/artifact-doctor/run.ps1 -Task Compare -App @{Pair='minilm.onnx'}
```

Exit 2 means blocked. Correct the indicated field or restore the named approved file and rerun. Exit 0 from `run.ps1` requires a real check. It prints actual ONNX graph inputs and outputs, including symbolic dimensions. The reader handles only these pinned exports. It enforces exact names and symbolic axes even where the app could bind by shape. Preprocessing and pooling are declarations checked against the example code's conventions; the graph cannot verify what your application executes. Runtime support, AVX2 availability, numerical agreement and prediction quality remain untested by this check.
