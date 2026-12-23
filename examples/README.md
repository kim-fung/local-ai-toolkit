# Choose a local AI example

Run commands from the repository root in a trusted checkout. Each example states its own prerequisites. Nothing in the skill ZIPs runs these tests. Use the supplied synthetic inputs, never customer data. See [compatibility](../docs/compatibility.md) for the scope of the evidence.

## Start with an application

| App | First exercise | Boundary |
|---|---|---|
| [Knowledge Assistant](knowledge-assistant/README.md) | Create a library, retrieve a notice and inspect a quoted answer. | Explicit persistent libraries; text and Markdown, narrow answer templates. |
| [Local AI Image Studio](image-studio/README.md) | Compare provisional captions and reviewed alt text before export. | Batch files, exact duplicates and manual OCR; review before publishing. |
| [Meeting notes](meeting-assistant/README.md) | Turn a timestamped sample into editable decisions, actions and unresolved questions. | The separate Whisper check uses locally synthesized English speech. No microphone. |
| [Local AI Explorer](local-ai-explorer/README.md) | Search a field log, compare a label and caption, then inspect session timings. | Native WinUI 3; models run on demand. |
| [Office guide · WinUI 3](winui-local-ai/README.md) | Start here for new Windows examples. Compare a keyword lookup and local MiniLM on the same sample questions. | Unpackaged Windows x64, app-local Windows App SDK, .NET 11 required. |
| [Knowledge Explorer](knowledge-explorer/README.md) | Search synthetic Markdown, ask a supported question and verify the cited span. Remove the source. | Existing WPF app; collections last one session. MiniLM and Qwen are optional. |
| [Private notes](private-notes/README.md) | Compare decisions across two sets of notes and fix a label. | Terminal; manual mode or a pinned local Qwen model. |
| [Receipt review](receipt-review/README.md) | Correct a decimal, reconcile the total and export a reviewed draft. | WPF; controlled receipt. Classic OCR requires package identity. |
| [Image organizer](image-organizer/README.md) | Import a batch, find exact duplicates and edit tags. | Local index; removing a record leaves originals intact. |
| [Streaming chat](chat-console/README.md) | Test cancellation, then select an approved local endpoint and model. | Terminal; launch and manage the provider separately. |
| [Performance dashboard](performance-dashboard/index.html) | Compare cold startup, latency and memory on the same workload. | Offline browser; [recorded results and import format](performance-dashboard/README.md). |

### Smaller experiments

- [Choose hardware with Windows ML](windows-ml-providers/README.md): try an NPU or GPU safely and fall back to the CPU.
- [Foundry Local starter](foundry-local-starter/README.md): summarize a text file with a model on your PC. Copy it to start your own app.
- [Node semantic search](node-semantic/README.md): use the ESM adapter from CommonJS and keep inference off the renderer.
- [Platform qualification](../docs/platform-32.md): separate observed machine prerequisites from eligibility and installed-device evidence.

- [Existing app integration](../docs/integration.md): rehearse a reviewed source addition and two recovery cycles with a disposable C# or Node consumer.
- [Runtime lab](runtime-lab/README.md): measure cold load, session reuse, concurrency and cancellation.
- [Windows CPU comparison](../docs/windows-runtime-compare.md): compare two pinned ORT distributions on the same three images.


- [Qwen3-4B note evaluation](larger-model/README.md): six of eight frozen questions passed; an unsupported question still received a forbidden answer.

- [Generate captions](local-caption/README.md) from two synthetic pictures. Check for unsupported details even when the object is correct.
- [Bound startup and disposal](worker-lifecycle/README.md) when a superseded request keeps a native worker busy.

- [Knowledge assistant](knowledge/README.md): retrieve an authorized passage, check the answer and citation, then revoke access. Compare with [held-out retrieval results](retrieval-quality/README.md) before generalizing.
- [Local chat adapters](local-chat/README.md): test an existing Ollama, llama.cpp or LM Studio integration against simulated responses, including cancellation and missing models.
- [Foundry Local notes](foundry-local-notes/README.md): exercise a synthetic workflow and separately check managed compilation and native library loading.
- [Direct GenAI](genai-direct/README.md): run one fixed Qwen3 copy task with the native GenAI libraries, without initializing a Foundry manager.

## Want to run pretrained inference?

The [CLI guide](../docs/cli.md) prints a suggested starting point without running a workload. Choose an example based on what you need to prove:

| Developer question | Workflow | Evidence to inspect |
|---|---|---|
| Can we generate directly from an existing cache? | [Cached Qwen](cached-qwen/README.md) | Exact-copy failure versus factual and format checks. No Foundry service or SDK activation. |
| Are my pinned files compatible? | [Artifact doctor](artifact-doctor/README.md) | Ports, declared preprocessing, tokenizer or labels, and digests before session creation. |
| Does ranking improve? | [Persistent search](document-search/README.md) | 120 documents, 60 answerable questions, 12 negatives, incremental invalidation and false accepts. |
| Can we change the export safely? | [Model lifecycle](model-lifecycle/README.md) | Reproducible active model/index pair, current permissions, interrupted switches and rollback. |
| Does quantization help my workload? | [Local inference benchmark](inference-bench/README.md) | Alternating process order, latency samples, throughput, concurrency and memory boundaries. |
| What changes a prediction? | [Vision robustness](vision-robustness/README.md) | Channel swaps, shifts, occlusion and unfamiliar inputs. Classification supplies no caption. |

Start with the [Windows ML pretrained walkthrough](pretrained/README.md). The smallest pack contains a 13,964,571-byte MobileNetV2 model and 31,675-byte label index. With approval and the required runtime already present, classify generated pictures. For text, compare FP32 and quantized MiniLM on the same five queries. Both use public pretrained weights and synthetic inputs. The [acquisition command](pretrained/acquisition.md) previews by default; execution is a separate opt-in.

## Have Node installed? Compare search results

```powershell
node examples/local-search/semantic.cjs guest auto maintenance
node examples/local-search/semantic.cjs guest auto tune
```

The first search ranks **Car repair** highest even though no words match. Its score disappears for the guest after access changes, including on rollback. The second search shows why coverage matters: an unfamiliar audio query can return a car document. [Inspect the training contexts and lexical baseline](local-search/README.md). No external model, download or local folder scan is needed.

## Have PowerShell 7? Check a proposed rollout

```powershell
pwsh -NoProfile -File examples/deployment-preflight/fleet.ps1 -Scenario failed-update
```

Expect **exit 2**, even though the x64 package qualifies for testing. [Look for the missing asset, graph, disk and rollback blockers](deployment-preflight/README.md). Run again without `-Scenario failed-update` to compare the eligible fictional plans. Then try the [performance lab](performance-lab/README.md): faster completion can accompany slower first tokens and higher peak memory.

## Already have the pinned Windows libraries? Train a model

Read the [prerequisites and telemetry limits](windows-ml-smoke/README.md) first. With approval for the local workload, run:

```powershell
pwsh -NoProfile -File examples/windows-ml-smoke/smoke.ps1 -RunLocal -Train
```

This fits three centers, writes an ONNX graph in memory, loads the cached runtime and checks its predictions. Look for six individual predictions, a challenge matrix and three elapsed times. Missing or mismatched prerequisites block the run. A correct runtime can still execute an inaccurate model.

## Connect an existing app

| Goal | Read first | What the local check exercises |
|---|---|---|
| Summarize two private notes | [Foundry Local notes](foundry-local-notes/README.md) | Fake provider, staged assets, fresh session per note, shared load and cleanup. Native adapter awaits target checks. |
| Read a label or receipt | [Desktop OCR](desktop-ocr/README.md) | Selection, language, late completions, identity and copy eligibility. No installed WPF host. |
| Generate an image description or short draft | [Windows AI operations](windows-ai-operations/README.md) | Synthetic readiness, filtering, cancellation and disposal; optional projection compilation. |
| Keep Mac support while adding a Windows backend | [Electron captions](electron-image-service/README.md) | Real child processes and simulated inference. No packaged Electron build. |
| Change providers without duplicate actions | [.NET pipeline](dotnet-local-pipeline/README.md) | Synthetic providers, cancellation, partial output and rollback. |

For a failure, start with the [first divergent step](../docs/troubleshooting.md). For a new framework, find the [application boundary](../docs/frameworks.md). Keep build, observed behavior, model quality and hardware placement as separate findings.
