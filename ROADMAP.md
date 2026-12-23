# Local AI Toolkit roadmap

This page describes the current preview. It is not a schedule or a commitment to future features.

## Newest work

Working summaries, chat and document answers through Foundry Local, model comparison, an MCP server and a `lait` package you can build yourself. These were tested on one Windows x64 PC, on the CPU. The most useful help now is a run on real hardware: a GPU, an NPU or an Arm64 PC.

## Scope

The source-only beta focuses on **Windows x64, the PowerShell demo, the .NET keyword search starter and reviewed search integration**. [Start with a known match and an intentional miss](README.md#try-offline-search-without-a-model). No model installation is required for this path.

The repository also includes coding-agent skills, reusable SDK examples and Local AI Explorer. Treat host activation, native deployment, other starters, model-backed chat and summaries, OCR, image description, transcription and accelerated inference as experiments. Check the [evidence for each route](docs/compatibility.md) before adopting it.

## Limitations

- This is a preview. Interfaces and generated output can change.
- Models, runtimes and datasets are not bundled and have their own terms.
- Support differs by operation and target. Installed delivery, disconnected use, Arm64, GPU and NPU behavior are not broadly verified. See [compatibility](docs/compatibility.md).
- Small sample checks are not accuracy estimates. Search can return a related passage that does not answer the question, and transcription or captions can be wrong.
- A skill appearing in a coding agent does not prove it was loaded or that its advice is correct.

## Stabilization priorities

- Safe previews, explicit approval and reliable undo for project changes.
- Clear diagnostics and fallbacks when a model or runtime is unavailable.
- Accurate documentation of what has and has not been verified.

## Path to a stable release

| Stage | What we want to learn | Evidence for moving on |
|---|---|---|
| First public beta | Can a new developer run the demo and explain both results? | Independent Windows x64 walkthroughs and reproducible fixes for setup blockers. |
| Onboarding and integration | Can developers edit a starter or add search to an existing project safely? | A small project built, tested and rolled back without losing user edits. |
| Target qualification | Which agent hosts and devices work beyond synthetic tests? | Versioned observations for unaided skill discovery, installed OCR and hardware placement. Keep untested routes experimental. |
| Release candidate | Can people upgrade and recover across supported versions? | Repeatable source archive, compatibility checks, reviewed notices, support boundaries and no unresolved release blockers. |

Tell us where you got stuck in [Discussions](https://github.com/kim-fung/local-ai-toolkit/discussions). For a reproducible problem, [open an issue](https://github.com/kim-fung/local-ai-toolkit/issues/new/choose) with fictional inputs. Follow [Security](SECURITY.md) for anything sensitive.
