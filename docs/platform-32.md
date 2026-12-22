# Windows platform qualification

For a quick example with **no machine inspection**, run `pwsh -NoProfile -File examples/platform-qualification/test-device.ps1`. All six synthetic targets remain on hold. Exit 0 means the checker worked. Use `-Report` for detailed JSON; `reason: synthetic-only` applies even to rows with no gaps. The x64 CPU example has 19 warm samples at 50 ms and one at 900 ms. Its nearest-rank p95 is 50 ms, while the maximum is 900 ms. Check both when spikes matter.

## Historical 0.32 baseline

The 9.672/9.752 ms comparison on this page was documented in `9d8bb27` on 2026-12-21. The linked runtime report records another observation. Neither pair establishes a performance ranking; exact execution revisions and raw traces are unavailable here.

**Five of ten evidence pairs observed on Windows x64. All ten release decisions remain on hold.** The useful result is the missing evidence per target. In particular, a direct CPU comparison worked; a Windows ML catalog session, packaged app and accelerator were not tested.

## Reproduce the preflight

From a trusted local checkout with PowerShell 7.4 or later:

```powershell
# Synthetic score tests and refusal check only. No inventory required.
pwsh -NoProfile -File examples/platform-qualification/test.ps1

# Only with permission to inspect the fixed locations below on Windows:
pwsh -NoProfile -File examples/platform-qualification/preflight.ps1 -Inspect
pwsh -NoProfile -File examples/platform-qualification/test.ps1 -Inspect
```

Without `-Inspect`, preflight exits 2 before inventory. Exit 0 means a report was produced, **not** that any target passed. The test recomputes the score and missing facts from the report and rejects changed totals, missing or repeated rows, non-boolean evidence and promoted decisions. This checks consistency, not provenance. Never accept a report as permission to run anything.

The [probe](../examples/platform-qualification/preflight.ps1) reads OS and shell architecture, checks named files in the checkout, its example caches, the default NuGet cache and two `%LOCALAPPDATA%/Programs` locations (`Ollama/ollama.exe`, `LM Studio/LM Studio.exe`). Electron is checked only under the image service's `node_modules/electron/dist`. It does not search PATH, enumerate profiles, read models, inspect listeners or launch a runtime. Use trusted fixed local volumes without concurrent writers. Missing, inaccessible, empty, linked, offline or mismatched files give no credit. A missing hint does not rule out a different installation. Output excludes paths and identifiers.

Only `*-pin` facts check SHA-256. All other file facts are nonempty-file hints, not verification of contents or versions. [Scoring](../examples/platform-qualification/score.ps1) gives one point per complete pair, none for a partial pair. The x64 runtime and native Arm64 checks are mutually exclusive on one host. **Do not aim for 10/10**, retain an archive to raise a score or combine facts across machines.

## Evidence and next decisions

Local snapshot, 2026-12-21. The last column is a plan for separately authorized trials, not actions taken by preflight. Stop if a prerequisite is unknown. Keep the manual workflow available.

| Target | Pair and observed boundary | Next evidence needed before reconsidering the hold |
|---|---|---|
| Windows ML | 1 · managed and native x64 DLL pins, 2.5.96. Direct ORT 1.28.3 CPU comparison only. | On the intended build confirm [installed providers](https://learn.microsoft.com/windows/ai/new-windows-ml/register-execution-providers) and driver compatibility. Treat catalog access, registration, placement and fallback as separate gates. No placement inference from a device list. |
| Foundry Local | 1 · SDK 2.5.0 archive and lock pin. [Static check](../examples/foundry-local-notes/qualify-offline.ps1) verified 17 packages, 270,976,886 bytes, then **blocked at isolation** (exit 3). | Review [current SDK](https://learn.microsoft.com/azure/foundry-local/reference/reference-sdk-current) against the pinned contract. Empty catalog settings can select Azure; process information may still be sent. Require verified egress isolation, disposable profile and qualified local model before considering initialization. |
| Windows AI APIs | 1 · imaging and text projections, App SDK AI 2.7.0. Caption, recognition and draft bindings compiled only. | Verify package identity, manifest, feature-specific [hardware and readiness](https://learn.microsoft.com/windows/ai/apis/), policy and permission. Stop unless already ready. Never initiate setup here. Review each output separately. |
| Desktop OCR | 1 · Windows SDK 10.0.26100.87 and WinRT references only. No recognition. | Confirm [identity in the caller](https://learn.microsoft.com/windows/apps/desktop/modernize/winrt-api-desktop-app-support), exact installed language and image bounds. Compare a synthetic printed line exactly. Verify missing-language refusal. |
| Standalone ORT | 1 · managed and native package archives. Direct ORT 1.32.0 CPU comparison succeeded. | Recheck graph, operator, shape and numerical tolerance on the intended worker. Require independent placement evidence for any [accelerator](https://onnxruntime.ai/docs/execution-providers/) claim. |
| Ollama | 0 · chat adapter present, executable hint absent. No request. | Owner must verify service ownership, loopback binding, [local-only configuration](https://docs.ollama.com/faq) and local model identity. Require refusal for remote models and unavailable service. |
| llama.cpp | 0 · native x64 shell, no matching b9000 archive. No generation this run. | Preserve the [archive removal practice](../examples/larger-model/README.md). For a separately approved repeat, confirm runtime and GGUF pins, template, bounded output and CPU backend. A direct run cannot qualify a server. |
| LM Studio | 0 · chat adapter present, executable hint absent. No request. | Verify [binding](https://lmstudio.ai/docs/cli/serve/server-start), authentication requirements and local model with the owner. Stop if the adapter cannot satisfy those requirements. No server startup or model loading. |
| Electron | 0 · host source present, project executable hint absent. 21 Node tests passed, not a packaged window. | On an approved installed build check [sender validation](https://www.electronjs.org/docs/latest/tutorial/security), renderer isolation, navigation cancellation, worker shutdown and native dependency architecture. |
| Arm64 | 0 · neither OS nor shell native Arm64. | Repeat on [Windows on Arm](https://learn.microsoft.com/windows/arm/faq). Verify actual app, worker and loaded native dependencies separately. Compare identical fixtures and errors; report emulated runs separately. |

## Replay device evidence without inspection (0.44)

```powershell
pwsh -NoProfile -File examples/platform-qualification/test-device.ps1
pwsh -NoProfile -File examples/platform-qualification/test-device.ps1 -Report
```

The [synthetic controls](../examples/platform-qualification/test-device.ps1) exercise a [separate assessment](../examples/platform-qualification/device.ps1). No inventory, inference or tracing. The second command prints the six example rows as JSON. Neither command changes the ten pairs above or qualifies hardware.

Read `target` as **OS / requested device**. Check `worker` separately: an x64 worker on Arm64 cannot fill the native row. `advertised` is a discovery hint. `requestDevice` is an observation about the request, not a record of which operators executed. In the x64/NPU example both requests report NPU. One has no operator observations; the other ran all three synthetic compute partitions on CPU. Neither supports an NPU-only claim.

For each sample read `operators` in encode, compute, decode order. `placement` describes **known slots only**. Require `coverage=complete` before interpreting a single device as exclusive. `partial` fallback means both requested and other devices executed; `full` means all slots observed, none on the requested device. `observed-incomplete` means other compute is known but the rest is unresolved. `unknown` fallback is not evidence of no fallback. The strict example flags any off-target compute. In real reviews, separate transfers from compute, preserve mixed results even if policy allows them, and require independently correlated execution evidence under the [target protocol](target-qualification.md).

Check `gaps` and the three budgets independently. The **fictional** limits are 500 ms maximum cold launch to first result, 50 ms nearest-rank warm p95 (same worker, queue through result), and 256 MiB maximum worker peak working set through each observation. Equality is within budget. Missing peaks prevent a within-budget result; a known excess still counts. These are not product limits, device memory measurements or sufficient sample sizes for performance claims. Even an empty gap list leaves `decision=hold`.

## Independent checks run outside the score

These are separate approvals, not steps triggered by `-Inspect`. Use only previously reviewed local assets and trusted tools. Do not fetch missing inputs.

```powershell
pwsh -NoProfile -File examples/foundry-local-notes/qualify-offline.ps1
pwsh -NoProfile -File examples/windows-ai-operations/check.ps1 -Inspect
pwsh -NoProfile -File examples/windows-runtime-compare/test.ps1 -RunLocal
node --test examples/electron-image-service/caption.test.cjs examples/electron-image-service/service.test.cjs
node --test --test-name-pattern='approval, local routing' examples/chat-console/chat.test.mjs
```

The [CPU comparison](windows-runtime-compare.md) matched all 3,000 MobileNet logits (maximum absolute delta 0, top-1 agreement 3/3). Both workers rejected a malformed graph, future IR and wrong channels and recovered on a valid input. Warm medians over 15 samples were 9.672 ms and 9.752 ms respectively, not a performance ranking. SDK compilation and the Windows ML distribution emitted CS1701 assembly unification warnings; neither proves installed binding compatibility. Only the pre-network chat guard test ran, not the mock listeners or live services.

Microsoft Learn guidance was checked for the Windows routes. Third-party references above are follow-up links from the existing [provider](providers.md) and [framework](frameworks.md) guides, not a fresh vendor verification. Keep [installed-target qualification](target-qualification.md), human review, deployment, tracing and distribution gates separate.
