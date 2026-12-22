# Qualifying Windows AI operations on a device

**No successful inference is claimed.** The [C# adapters and offline checks](../examples/windows-ai-operations/README.md) target an already installed, packaged Windows 11 app on a qualified Copilot+ NPU device. This is a narrower target than every platform option Microsoft documents. Do not install, update, change settings or acquire a component as part of these checks.

## Evidence from 2026-12-21

| Check | Observation | Limit |
| --- | --- | --- |
| `check.ps1` | 37 caption, 43 generation and 27 recognition cases passed with doubles. The earlier 34 caption and 40 generation cases remain a historical observation. | Simulates separate probes, consent, cancellations, filtering and cleanup; not device behavior. |
| `check.ps1 -Inspect` | All three compiled together with SDK 11.0.101, .NET refs 11.0.1, cached Windows SDK .NET 10.0.26100.87 and Windows App SDK AI 2.7.0. Six CS1701 assembly unification warnings. | No execution of projections. Not a build against the complete app's resolved SDK or proof of runtime compatibility. |
| `check.ps1 -CheckIdentity` | On Windows build 26300 the test process had no package identity. All three simulated requests returned `Deployment` before a probe. | Real [process identity check](https://learn.microsoft.com/windows/msix/detect-package-identity), synthetic adapters. Says nothing about another process, the machine's NPU, drivers, model presence or access. |

## Device qualification matrix

All installed-device rows below are **open**. Use only authorized, already prepared targets and disposable synthetic inputs. Verify the installed process and shipped manifest, initialized matching runtime, serviced build and feature availability, supported market, hardware, policy and per-request consent **before** the corresponding readiness call. Require MSIX, `systemAIModels` and, for this sample, applicable `MaxVersionTested` ≥ `10.0.26226.0` (not the minimum OS). See [Microsoft setup](https://learn.microsoft.com/windows/ai/apis/get-started) and the [hardware table](https://learn.microsoft.com/windows/ai/apis/).

| Target or condition | Check | Acceptance |
| --- | --- | --- |
| Qualified NPU, [Text Recognition](https://learn.microsoft.com/windows/ai/apis/text-recognition) | `TextRecognizer.GetReadyState()`; when ready, [async recognition](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.imaging.textrecognizer.recognizetextfromimageasync?view=windows-app-sdk-2.0) of two printed lines, then a blank image | Compare line order, punctuation and digits exactly. Blank should yield `Empty`. No caption substitution. |
| Qualified NPU, [Image Description](https://learn.microsoft.com/windows/ai/apis/image-description), outside China | `ImageDescriptionGenerator.GetReadyState()`; when ready, describe a known simple scene | Review the brief draft for invented objects and attributes. Only `Complete` with nonblank text yields a draft; blocked output stays hidden. |
| Qualified NPU, [Phi Silica](https://learn.microsoft.com/windows/ai/apis/phi-silica), outside China, stable SDK ≥ 2.6.4 for token-free access | `LanguageModel.GetReadyState()`; when ready, request a short reminder with a specified day | Review day and claims. Reject incomplete, moderated or denied results. No progress text, actions or automatic publishing. |
| CPU-only, GPU-only or unknown hardware | Withhold NPU qualification | No probe or fallback. Neither imaging operation supports CPU/GPU. Phi Silica has a separate GPU route with build, SDK, hardware, driver and Developer Mode requirements; excluded here. |
| Missing identity, capability or runtime; unsupported market; refused policy or absent, withdrawn or mismatched consent | Check each prerequisite independently | Stop before probing. On withdrawal during work cancel and discard, even if completion races cancellation. |
| Eligible app offline, component absent, disabled or lost; then a separate already-ready offline restart | Compare each feature's [readiness](https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.windows.ai.aifeaturereadystate?view=windows-app-sdk-2.0) independently | Only `Ready` allows creation. No `EnsureReadyAsync`, retries, network fallback or configuration changes. Treat unknown states and native exceptions as non-success. |
| Replacement or shutdown during creation and inference | Cancel each operation separately, await cleanup, recheck permission and current request before publication | No stale draft. Release model and buffer before disposing borrowed bitmap. Verify actual cancellation latency and network isolation independently. |

Record only approved non-content evidence: OS build, package/runtime and SDK versions, device class, feature, gate outcome, cancellation/cleanup timing and reviewer verdict. Keep prompts, images, transcripts, drafts, identifiers and native errors out of logs. A pass for one feature never qualifies another.
