# Dependency and notice review

## What would leave the repository?

The [allowlist](../tools/collection.ps1) and [packager](../tools/package-all.ps1) describe three standalone skills, a plugin and a catalog archive. Their inputs are Markdown, PowerShell and JSON. The list excludes examples, model files, runtime binaries, repository-level license files and this page. The tracked source review found no root distribution license. A future root license alone would miss independently copied skill folders.

Before distribution, review the provenance of prose, scripts, code fences, templates and synthetic fixtures. Identify copied or adapted portions and their exact sources. Links alone do not establish permission to import content. Add approved license and notice files to every applicable delivery route, updating the allowlist, verification and packaging tests together. Inspect each extracted archive and direct folder independently.

## Inputs to review separately

The [Qwen trial](../examples/cached-qwen/README.md) includes project-authored inference code and a manifest of locally observed digests. No cached weights, tokenizer files, original model templates, service binaries or runtime DLLs belong in a release. Before any third-party delivery, review each upstream model, export terms, template and tokenizer rights, permitted cache reuse and local implementation provenance independently. Success on the developer's machine grants no redistribution rights.

The [pretrained walkthrough](../examples/pretrained/README.md) uses an external pack only. [Pinned metadata](../examples/pretrained/assets.json) covers an ONNX Model Zoo MobileNetV2 graph, two MiniLM exports, a vocabulary and labels. Verify each export's origin, upstream model card, notices, ImageNet and WordNet label obligations, tokenizer provenance and permitted uses. Local testing and a repository license tag are insufficient for redistribution. No model, vocabulary or label file belongs in the skill archives.

| Surface | Evidence and open checks |
|---|---|
| Referenced skills and documentation | [WinML CLI](https://github.com/microsoft/winml-cli/blob/f3df4f42c/LICENSE.txt) and [WinApp CLI](https://github.com/microsoft/winappCli/blob/17f8fb1ee/LICENSE) have MIT repository licenses. Check file exceptions and preserve applicable notices if incorporating material. MicrosoftDocs Agent Skills separates [content terms](https://github.com/MicrosoftDocs/Agent-Skills/blob/245898aba/LICENSE) (CC BY 4.0) and [code terms](https://github.com/MicrosoftDocs/Agent-Skills/blob/245898aba/LICENSE-CODE) (MIT). Confirm the classification of mixed files, source attribution and modifications before reuse. |
| [Foundry notes](../examples/foundry-local-notes/Notes.csproj) | The [2.5.0 NuGet license](https://www.nuget.org/packages/Microsoft.AI.Foundry.Local/2.5.0/License) shows MIT. The [product terms](https://github.com/microsoft/foundry-local/blob/a4c4f444f/LICENSE) distinguish SDK and CLI. Review native dependencies, providers, third-party notices and each model separately. Do not assume CLI redistribution rights from SDK terms. |
| [Binding checks](binding-checks.md) and [Windows ML smoke example](../examples/windows-ml-smoke/README.md) | [Windows ML 2.5.96](https://www.nuget.org/packages/Microsoft.Windows.AI.MachineLearning/2.5.96/License) and [WindowsAppSDK.AI 2.7.0](https://www.nuget.org/packages/Microsoft.WindowsAppSDK.AI/2.7.0/License) specify distributable code and conditions in section 3. Check the exact deployed versions, SDK references, ONNX Runtime, provider terms and accompanying notices. Keep cached references and temporary outputs out of releases. |
| [Electron caption example](../examples/electron-image-service/README.md) | The proposed app stages Node, `@huggingface/transformers` 3.8.1, `onnxruntime-node` 1.21.0, `sharp`, libvips and model assets. Resolve the complete tree per platform, including Electron and native codecs where shipped. Check source availability or relinking obligations where applicable. Review the original model and conversion, tokenizer, processor and external weights individually. |

## Evidence needed to lift the hold

For each artifact, record its revision and digest, target platform, file or component, direct or transitive origin, exact version and source, modifications, rights holder, license text and exceptions, permitted use and redistribution, required notices and their installed paths. Include any source delivery obligations, reviewer, date and unresolved questions. Distinguish linked, build-only, bundled and separately acquired assets. Check offline availability of required notices and obtain consent before downloads or accepting terms.

Compare the resolved dependency graph with actual shipped files. Retain license texts, copyright statements, attribution and accompanying notice files as required. Block or remove unresolved inputs and repeat the review after changes to dependencies, terms or packaging. No package restore, binary inspection, model acquisition or legal determination was performed for this review.
