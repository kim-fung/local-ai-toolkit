# Windows local AI development landscape, 2026

**Start with the failure you need to prevent.** A good model benchmark does not show that a packaged app can find its weights, keep a document on the PC or cancel work when its window closes. Conversely, a working app does not justify changing runtimes just because a new backend is available.

## Three decisions to make separately

1. **What produces the answer?** For a receipt total, use existing text when possible, OCR for pixels and deterministic validation for currency. For fuzzy retrieval, compare an embedding index against keyword search on labeled queries. [Workload prompts](workloads.md) give acceptance checks for each.
2. **Where does it run?** An app-owned runtime can pin dependencies but the app team must service them. A shared local service can reuse an existing model but may be stopped or configured for remote processing. A browser worker avoids a native bridge but needs locally available assets and a viable device or CPU path. Compare [deployment options](providers.md) before selecting an accelerator.
3. **What proves it works?** Use the [host recipe](frameworks.md) for cancellation and packaging. Compare output quality, cold start, repeat latency and peak memory on the same fixtures. Record hardware traces separately from output. Test missing assets and disconnected first launch, not just warm caches.

## Which skill owns the task

| Request | Start here | What remains for the application |
|---|---|---|
| “Compile or benchmark this supported model.” | Microsoft's [Windows ML CLI skills](https://learn.microsoft.com/windows/ai/new-windows-ml/command-line/getting-started/agent-skill/): `use-winml-cli` for preparation and benchmarking, `adding-model-support` for CLI contributions, `auto-optimize` for requested latency experiments. | Verify the shipped artifact, actual partitioning and user-visible latency. If the task is only to explain an installed app's fallback, inspect that build before rebuilding anything. |
| “Which Foundry Local binding supports this operation?” | [MicrosoftDocs' Foundry Local skill](https://github.com/MicrosoftDocs/Agent-Skills/blob/245898aba/skills/microsoft-foundry-local/SKILL.md) for online lookup. Check the resolved binding and native dependencies. | Confirm which variant is cached for the deployed account and what happens offline. A hosted Foundry deployment is a different boundary. |
| “Does this desktop process have package identity?” | [WinApp identity skill](https://github.com/microsoft/winappCli/blob/17f8fb1ee/plugins/winapp/skills/winapp-identity/SKILL.md) for identity work. For a broader .NET choice, see [technology-selection](https://github.com/dotnet/skills/blob/33c0c744b/plugins/dotnet-ai/skills/technology-selection/SKILL.md). | Check API readiness and output in the actual process. Neither a framework change nor a new inference engine follows from an identity problem alone. |
| “Can our existing app keep working offline if we replace the encoder?” | Use this independent preview's [migration assessment](../plugins/windows-local-ai/skills/windows-local-ai-migrate/references/migration.md) to compare the incumbent and candidate. | Retain the matching old encoder and index, check access revocation and retrieval quality, then rehearse rollback. Use [verification](../plugins/windows-local-ai/skills/windows-local-ai-verify/references/verification.md) for observed results. |

If a specialist workflow answers the whole question, stop there. The reason to use this collection is to connect decisions across the model, host and installed release, especially when keeping an existing engine is a valid outcome. A skill is guidance, not a runtime, an installation grant or proof of device support.

**Evidence scope, 2026-12-21:** Microsoft Learn and indexed OpenVINO, Transformers.js and ONNX Runtime material inform the runtime choices. Recheck current repository rules and documentation before relying on external skill routes. No listing, endorsement, live host qualification or redistribution permission is implied.
