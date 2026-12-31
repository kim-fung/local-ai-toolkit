# Caption two generated images offline

**Experiment.** See [all examples](../README.md).

This Windows x64 example draws a clock and a stop sign in memory. It accepts no image paths. Only the acquisition command requests remote files; inference never fetches missing assets. From the repository root:

```powershell
# Default: no model or network. Tests guards and preprocessing/decoding controls.
pwsh -NoProfile -File examples/local-caption/test.ps1

# Optional online step after reviewing the model and budget below.
pwsh -NoProfile -File examples/local-caption/acquire.ps1 -Download

# Offline: generate captions and check both results. No acquisition fallback.
pwsh -NoProfile -File examples/local-caption/test.ps1 -RunLocal
```

For inference alone use `run.ps1 -Real`. Both modes require PowerShell 7, .NET SDK 11.0.101, runtime/reference pack 11.0.1 and the existing DLL cache checked by [ort-runtime.ps1](../ort-runtime.ps1) (Microsoft.Windows.AI.MachineLearning 2.5.96, System.Numerics.Tensors 9.0.0). No package restore. The .NET 8 assembly reference can produce CS1701 under this compiler. Real mode requests CPU, checks ORT 1.28.3 and disables ORT telemetry. No provider-placement or network trace is claimed.

The [image organizer](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/image-organizer/README.md#generate-a-provisional-caption-for-one-image) compiles a separate entry point for explicitly selected images. It shares the verified model and decoder, not the synthetic command's input handling.

## Source and accounting

[Xenova/vit-gpt2-image-captioning](https://huggingface.co/Xenova/vit-gpt2-image-captioning/tree/077550ae0729f9af280c9d885ea9b0380fc8e815) is an ONNX conversion of [nlpconnect/vit-gpt2-image-captioning](https://huggingface.co/nlpconnect/vit-gpt2-image-captioning). Both model cards declare [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0). No weights are redistributed. Review license and training-data suitability independently before shipping.

The [revision metadata](https://huggingface.co/api/models/Xenova/vit-gpt2-image-captioning/revision/077550ae0729f9af280c9d885ea9b0380fc8e815?blobs=true) supplied sizes, LFS SHA-256 for the graphs and Git blob IDs for the four JSON files before initial acquisition. After checking those blob IDs, we pinned SHA-256 for all six files in [assets.ps1](assets.ps1). These checks establish byte identity, not a security audit or publisher signature. Only data is downloaded, no remote scripts or custom operators.

The ignored `.assets/` holds 244,535,005 model bytes (243,731,399 graph bytes plus 803,606 JSON bytes) and `reservations.txt`. Each missing file's full size is charged and flushed before its request, even on failure; no application retries. The 1,500,000,000-byte cap counts reserved asset payloads, not protocol overhead. Existing valid files cost nothing; mismatches stop rather than overwrite. Keep the ledger intact across attempts. Allow space for a second verified copy and runtime DLLs during inference. Each run removes its temporary directory on normal exit or handled failure. Use a trusted, fixed local checkout.

## What counts as a hit

The generated RGB rasters already have the pinned 224×224 size. Channels are planar, divided by 255, then normalized with mean and standard deviation 0.5. ViT returns 197×768 features. The uncached GPT-2 decoder starts at 50256, greedily selects the final position's highest logit and must emit EOS (50256) within 24 steps. GPT-2 byte decoding uses the inverse vocabulary and strict UTF-8; no input text or BPE merges are needed. Only pixels, hidden states and generated IDs reach the graphs.

The test requires `clock` on the clock and `stop sign`, `red` and `blue` on the sign, with neither object named on the opposite fixture. A miss exits nonzero. These are two synthetic smoke checks, not general accuracy or grounding evidence. A fluent caption may invent details, such as calling the clock's plain background a wall.
