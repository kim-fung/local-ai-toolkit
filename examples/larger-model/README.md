# Qwen3-4B on the frozen note questions

**Experiment.** See [all examples](../README.md).

**6/8, quality_failure (exit 1).** On Windows x64 with PowerShell 7.6.11, the first complete run passed both date questions, both permit questions, `correction` and `similar-name`. `proposal` was a **mismatch** (not necessarily a factual error); `missing-vote` was **forbidden** (a listed counterclaim instead of UNKNOWN). Only one of three unsupported questions passed. The threshold remains eight passes.

The runner compiles the pinned [original Corpus.cs](../generation-quality/Corpus.cs) in memory and uses its ordered `Cases`, `Request` and `Grade` directly. Only the synthetic request goes into the Qwen3 user turn. A fixed empty thinking block starts the assistant turn. No system instruction, retrieval, remote model code, server or user input. Each question gets a fresh offline `llama-completion` process, four CPU threads requested, zero GPU layers, temperature zero, 512-token context, at most 64 generated tokens and a 90-second process deadline. The runner checks reported prompt length against 192 after generation and strips only the [b9000 end marker](https://github.com/ggml-org/llama.cpp/blob/1a03cf47f67be591699d1f0f7ca28e1ed6eb8c7e/tools/completion/completion.cpp). Missing marker or blank answer counts as incomplete. Only labels are published.

An earlier launch blocked at `east-first` without a score: the child crashed during startup with profile variables cleared. Reproduced with a separate synthetic smoke prompt; pointing profile and temp variables at the isolated extraction directory resolved it. No case selection, prompt changes or answer retries. The [earlier runs](../generation-quality/README.md) used a different tokenizer/decoder stack, output handling, models and quantization. This is the same strict answer key, not a controlled size comparison, general ranking or real-notes qualification. Greedy decoding matches the comparison protocol rather than the model card's sampling recommendations.

## Reproduce locally

From the repository root with PowerShell 7.4+:

```powershell
pwsh -NoProfile -File examples/larger-model/test.ps1  # isolated guard fixtures, no assets needed
pwsh -NoProfile -File examples/larger-model/run.ps1   # blocked before cache access (2)
pwsh -NoProfile -File examples/larger-model/run.ps1 -RunLocal
```

The last command requires trusted, separately approved assets in ignored `examples/larger-model/.local/`. Nothing downloads automatically. Keep this directory private and free of links and concurrent writers. Size and SHA-256 are checked before extraction. The runner removes its unique extraction directory on handled exit; after forced interruption check for remaining processes and files. Remove the zip after use. Offline flags and a minimal child environment are not an OS sandbox or network isolation test. Exit 0 requires eight passes; exit 2 is blocked with no score.

| Local filename | Reviewed source | Bytes | SHA-256 |
|---|---|---:|---|
| `Qwen3-4B-Q4_K_M.gguf` | [Qwen3 4.0B post-trained model card](https://huggingface.co/Qwen/Qwen3-4B-GGUF/blob/bc640142c66e1fdd12af0bd68f40445458f3869b/README.md), [Apache-2.0](https://huggingface.co/Qwen/Qwen3-4B-GGUF/blob/bc640142c66e1fdd12af0bd68f40445458f3869b/LICENSE), [pinned file](https://huggingface.co/Qwen/Qwen3-4B-GGUF/blob/bc640142c66e1fdd12af0bd68f40445458f3869b/Qwen3-4B-Q4_K_M.gguf) | 2,497,280,256 | `7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5` |
| `runtime.zip` | [llama-b9000-bin-win-cpu-x64.zip, asset 410348868](https://api.github.com/repos/ggml-org/llama.cpp/releases/assets/410348868), MIT, [prior review](../chat-console/README.md) | 15,918,662 | `8294e287933d3212aa93a32e1ceb800722bede14d9692d405679d4ba77cf05db` |

Published LFS and release digests matched the pinned files above (2,513,198,918 bytes total). The verified weights stayed ignored; the archive, runtime and smoke log were removed. No assets are redistributed.
