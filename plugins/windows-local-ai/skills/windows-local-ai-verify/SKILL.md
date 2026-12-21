---
name: windows-local-ai-verify
description: Use when verifying or diagnosing local inference in an existing Windows app, including output quality, offline behavior, CPU/GPU/NPU placement, fallback and benchmarks. Not for adding features, choosing or migrating providers, or general PC diagnostics.
---

# Verify an existing inference path (opt-in preview)

Start with the requested claim, not the hardware list. "Does our installed classifier actually use the NPU?" calls for verification. Change only the action to "Move our classifier to the NPU" and the job is implementation. A request to choose a fallback is selection; testing whether a configured fallback violates policy is verification. Sorting filenames needs neither.

## Agree on the boundary

- Advice ends with a plan. For diagnosis, explain the reason and intended check. Start from supplied evidence and permitted project files. Ask before inspecting a device, running a workload or collecting traces unless the exact action is already authorized. Specify scope, side effects, retention and cleanup. Do not edit code, change settings, install, download, elevate, switch providers or send data as part of diagnosis. No paid tools, vendor utilities, companions or online lookup required.
- Record the existing feature, expected result and unacceptable errors for each target and mode. Separate actual target evidence from the development host. Ask one consequential question at a time, such as “Must every model operation run on the NPU, or only the expensive layers?” Do not relax a requirement because evidence is missing.
- Check the deployed app build, binding, process architecture, OS, identity, runtime and native dependencies, provider, driver, model variant and processor against permitted versions, release channel, region, rights, language and resource limits. Reconcile the active feature flag and call site with the installed payload. A package reference alone is not a route. Unknown hard requirements block certification. Exclude experimental builds from production; never experiment without explicit development authorization and synthetic data.
- Define where local processing must stay. Include input capture, helpers, model acquisition, extensions, logging, telemetry, crash reports, output and sync. Use synthetic inputs and redacted aggregates. Never submit private material to tools or documentation sites. Loopback is not proof of local inference; denied setup is not cloud consent.

## Test only the authorized scope

First find the earliest mismatch between expected and actual behavior. A local test may cover a different platform or flag. Distinguish a wrong input tensor, wrong output decoding and a provider failure before assigning a cause. For an explicit repair hand the reproducible case to implementation; diagnosis alone permits no edits.

2. Trace the same request from requested device through selection and assignment to actual execution. Distinguish CPU preprocessing from CPU graph partitions. Report mixed execution, fallback reason and opaque partitions explicitly. Inventory, activity graphs, successful session creation and faster timings cannot establish placement.
4. Distinguish first use from cached restart. Check attempted egress as well as disconnected operation. Use authorized isolated failure cases only. On cancellation or denial stop; after partial output reconcile side effects before any explicit restart. Require bounded recovery, no duplicate actions, no silent cloud transfer and a usable rest of the app. If a required accelerator is lost, expect unavailable rather than hidden CPU fallback.

## Return one finding per claim

State target, evidence, observed result against threshold, what changed (normally nothing), failure and recovery, and the smallest decisive next check. Mark each claim verified, failed, blocked or untested. Keep a working incumbent; identify a bottleneck before proposing tuning. If the target is absent, specify the exact app action, input and missing trace or output. Retest after changes to build, dependencies, model, policy or device. Never extrapolate to an untested fleet.
