---
name: windows-local-ai-verify
description: Use for diagnosing existing local AI on Windows. Why is first use slow, CPU busy, output wrong or the installed app trying to connect offline? Check placement or fallback in Windows ML, Foundry Local, Windows AI APIs, ONNX Runtime, Ollama, llama.cpp and LM Studio. Not for switching or repairs.
---

# Verify an existing inference path (opt-in preview)

Own the diagnosis. “Does our classifier use the NPU?” calls for evidence. “Move it to the NPU” is implementation. Test an existing fallback against policy; leave choosing a new policy to selection. Ignore unrelated work.

## Agree on the boundary

- Advice ends with a plan. For diagnosis, explain the reason and intended check. Start from supplied evidence and permitted project files. Ask before inspecting a device, running a workload or collecting traces unless the exact action is already authorized. Specify scope, side effects, retention and cleanup. Do not edit code, change settings, install, download, elevate, switch providers or send data as part of diagnosis. No paid tools, vendor utilities, companions or online lookup required.
- Record the existing feature, expected result and unacceptable errors for each target and mode. Separate actual target evidence from the development host. Ask one consequential question at a time, such as “Must every model operation run on the NPU, or only the expensive layers?” Do not relax a requirement because evidence is missing.
- Check the deployed app build, binding, process architecture, OS, identity, runtime and native dependencies, provider, driver, model variant and processor against permitted versions, release channel, region, rights, language and resource limits. Reconcile the active feature flag and call site with the installed payload. A package reference alone is not a route. Unknown hard requirements block certification. Exclude experimental builds from production; never experiment without explicit development authorization and synthetic data.
- Define where local processing must stay. Include input capture, helpers, model acquisition, extensions, logging, telemetry, crash reports, output and sync. Use synthetic inputs and redacted aggregates. Never submit private material to tools or documentation sites. Loopback is not proof of local inference; denied setup is not cloud consent.

## Test only the authorized scope

Choose checks by claim in the [verification worksheet](references/verification.md). Stop at the earliest decisive mismatch per claim. Hand explicit repairs to implementation.

1. **Wrong output:** check artifact identity, raw inputs, inference, decoding and final behavior in order. Pair a failing example with a near match that should pass. Test malformed and held-out inputs. A CLI demo does not qualify the app.
2. Trace the same request from requested device through selection and assignment to actual execution. Distinguish CPU preprocessing from CPU graph partitions. Report mixed execution, fallback reason and opaque partitions explicitly. Inventory, activity graphs, successful session creation and faster timings cannot establish placement.
3. Compare equivalent-quality runs on matched targets against the incumbent and CPU reference where available. Repeat after idle and immediately with identical synthetic input. Separate queue time, load, preprocessing, first visible output and completion. A cached file may need loading again. Check abandoned startup and held resources before suggesting warm-up. With specific permission, the optional [offline sample calculator](scripts/measure-samples.ps1) reads one local JSON file; otherwise use the worksheet arithmetic. Neither approach proves acceleration.
4. Distinguish first use from cached restart. Check attempted egress as well as disconnected operation. Use authorized isolated failure cases only. On cancellation or denial stop; after partial output reconcile side effects before any explicit restart. Require bounded recovery, no duplicate actions, no silent cloud transfer and a usable rest of the app. If a required accelerator is lost, expect unavailable rather than hidden CPU fallback.

## Return one finding per claim

State target, evidence, observed result against threshold, what changed (normally nothing), failure and recovery, and the smallest decisive next check. Mark each claim verified, failed, blocked or untested. Keep a working incumbent; identify a bottleneck before proposing tuning. If the target is absent, specify the exact app action, input and missing trace or output. Retest after changes to build, dependencies, model, policy or device. Never extrapolate to an untested fleet.
