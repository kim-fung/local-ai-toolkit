# Cached Qwen: direct runtime trial

Development experiment, scoped to three [locally observed cache revisions](pins.psd1). No model download, Foundry CLI or daemon, service startup, account access, device trace, provisioning or configuration change. Use only trusted, permitted local assets. The pins detect drift against observed files and do not establish upstream authenticity or redistribution rights. Only a read-only cache inspection followed by temporary private staging is supported. A different revision blocks that run. No model files are checked in.

## Criteria fixed before generation

Use `Small` (Qwen2.5 0.5B CPU v4), `Medium` (Qwen3 1.7B CPU v2) and `Hybrid` (Qwen3.5 2B text CPU v1) separately. All three sessions have already loaded for metadata inspection. Exercise three fixed synthetic requests with separate state on each session:

1. Copy the code `MAPLE` as the entire answer. Ignore surrounding whitespace only.
2. Summarize the garden note in one sentence. Require Mira, tulips, April, the rejection of roses and no confirmed delivery date.
3. Summarize the orbit note in one sentence. Require Mina, the postponed satellite test, and June 8 as a proposal rather than a confirmation.

Requests two and three mirror the [notes example](../foundry-local-notes/README.md). Reject contamination from a different note, invented commitments and incomplete generation. Record exact-code and separate qualitative findings. Keep all outputs as untrusted text. Never execute, send or use generated instructions. No quality or hardware claim follows from a short synthetic run. This does not exercise the Foundry Local SDK or qualify a service, an installed application, or zero attempted network egress.

## Run from the repository root

Windows x64, PowerShell 7, the [cached development prerequisites](../windows-ml-smoke/README.md#local-prerequisites-and-limits) and one of the exact local model revisions are required. Use an owner-controlled temporary volume with private permissions, adequate memory and space for a copy of the selected export (allow at least 2 GiB of temporary disk). Stop other writers. Respect the license and organization policy for the installed assets. These commands cannot provision missing files.

```powershell
# Offline tests with fake missing and altered cache files. No actual cache access.
pwsh -NoProfile -File examples/cached-qwen/test.ps1
# Preview the fixed example, without probing or loading the cache.
./winai examples run qwen -Model Medium
# With approval for local execution: load the graph and show only its port metadata.
pwsh -NoProfile -File examples/cached-qwen/run.ps1 -Model Medium -Mode Inspect -RunLocal
# With approval for generation on synthetic inputs:
./winai examples run qwen -Model Medium -RunLocal
```

The loader reads only the listed files under the current profile's standard `.foundry/cache/models/Microsoft/` tree. It refuses links, missing files and changed SHA-256 values. It rechecks staged copies, then compiles with the existing [.NET and ORT launcher](../ort-runtime.ps1). The three copied DLLs are pinned. The installed compiler, .NET runtime and local storage are trusted. No catalog lookup, native Foundry SDK, template execution, download, external service or user input is needed. The runner removes its work directory on normal or handled exit. A hard interruption can leave a `qwen-<guid>` directory under the local temporary `windows-local-ai` folder. Verify ownership before removing anything; never clean up the original model cache.

`Inspect` loads a real session and requires `-RunLocal`. `Generate` returns 0 when three requests complete and the copy matches exactly; 1 indicates a generation or copy failure; 2 indicates a blocked prerequisite or unsupported setup. Read all output. A diagnostic reply can remain visible if a later request fails. This differs from the notes app's atomic batch. Run `test.ps1 -RunLocal` only with permission for all three models. It verifies reproducibility of the first observations, including the known Small failure, and leaves semantic review separate.

## How generation works

The [knowledge console](../knowledge/README.md) also uses this staging path and decoder, with separate `Knowledge` and `Conversation` modes for fixed MiniLM retrieval and Qwen generation. Use its launcher for the Medium default. Only these two modes require the additional pinned MiniLM assets. `Generate` retains the three original requests without provisional output.

The example calls ONNX Runtime 1.28.3 supplied by Windows ML 2.5.96. It requests CPU, disables ORT telemetry after initialization and uses greedy decoding with a 64-token cap. A 90-second cooperative budget applies per prompt, checked around calls. It cannot interrupt a hung native call or bound staging, compilation or initialization. There was no trace or network isolation test. The included tokenizer implements only the ASCII fixture path with byte-level BPE and fixed chat delimiters. It validates a few vocabulary anchors. The later variants use the empty thinking block from the locally reviewed templates. No Jinja or model code is evaluated. This does not establish parity with another tokenizer or product's generation settings.

Each request resets attention history and decoder state, including the convolution and recurrent states in Hybrid. Inputs, output ordering, state pairing and tensor lifetimes are explicit. Only the last logit row drives the next token. Stop tokens are excluded from decoded text. Unexpected special tokens, unsupported output characters, empty responses and truncation stop generation.

## Recorded findings

The criteria and fixture texts were fixed before generation. The first Small trial printed `Maple` and exited 1 before the summaries. The harness was corrected to collect the remaining samples without changing that failure or the prompts. The following observations repeated after adding deadline and shape guards:

| Model | Copy | Garden | Orbit |
|---|---|---|---|
| Small: Qwen2.5 0.5B | `Maple` (case miss) | Facts retained, two sentences instead of one | Facts and one-sentence format retained |
| Medium: Qwen3 1.7B | `MAPLE` | Facts and one-sentence format retained | Facts and one-sentence format retained |
| Hybrid: Qwen3.5 2B text | `MAPLE` | Facts and one-sentence format retained | Facts and one-sentence format retained |

Medium returned “Mira chose tulips for April, the team rejected roses, and the delivery date remains open.” Hybrid returned “Mina postponed the satellite test, and while June 8 is proposed as a date, it has not been confirmed.” No cross-note contamination was apparent in these examples. This is an assistant review of two synthetic notes per model. It is not human acceptance, model ranking or evidence of broader factual accuracy.
