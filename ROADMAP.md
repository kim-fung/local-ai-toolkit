# Scope and limitations

This page describes the current preview. It is not a schedule or a commitment to future features.

## Scope

Windows Local AI helps developers add offline search, chat, OCR, image description and transcription to Windows apps. It includes coding agent skills, a CLI, adapters, starters and examples. You keep your framework and choose your runtime.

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