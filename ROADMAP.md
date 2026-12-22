# Scope and limitations

This page describes the current preview. It is not a schedule or a commitment to future features.

## Scope

The source-only beta focuses on **Windows x64, the PowerShell demo, the .NET keyword search starter and reviewed search integration**. [Start with a known match and an intentional miss](README.md#try-offline-search-without-a-model). No model installation is required for this path.

The repository also includes coding-agent skills, reusable SDK examples and Local AI Explorer. Treat host activation, native deployment, other starters, model-backed chat, OCR, image description, transcription and accelerated inference as experiments. Check the [evidence for each route](docs/compatibility.md) before adopting it.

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
