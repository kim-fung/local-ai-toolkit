---
name: windows-local-ai-migrate
description: Use for Windows local AI migration. Should we keep Ollama? Replace a provider, remove a service, add a second backend, change encoders, rebuild an index or roll back a switch. Standalone. Not for new features, placement diagnosis alone or unrelated edits.
---

# Change providers without losing a working feature

"Should we switch?" ends with advice. If no gap exists, recommend retention and stop before loading recipes. An explicit migration is a requirement, not a comparison. Plan the named change even at parity. For requested edits explain the test and implement reversibly. A trial never authorizes shipping, removal or default changes.

## Decide what may change

1. Trace the feature call through registration, deployed flags, target build, lockfiles and installer within permitted project access. Identify the active provider **per operation**, not by package presence. Unknown deployed flag? Keep both possibilities. Separate the observed machine from each supported target and clean, cached and disconnected operation.
2. Name the gap, user-visible result, unacceptable errors, quality and latency floors and what must stay fixed. Respect the requested destination and exclusions. If decisive, ask one question such as “Can the model change after updates, or must every install reproduce this revision?” Don't ask the user to pick an SDK.
3. For open choices compare keeping or tuning the incumbent with replacement or one added capability. Prefer an applicable Microsoft option on comparable fit. Explain trade-offs and uncertainty. Retain a suitable incumbent absent a concrete gain. Account for installation, memory, servicing and support costs of a second backend. Never substitute another provider silently.
4. For each target, qualify output and semantics, binding and native dependencies, OS, architecture, identity, device, region, release channel, model and processor revision, rights, provisioning, offline behavior and fallback. Mark each satisfied, violated, conditional or unknown with evidence and a retest condition. Exclude conflicts. Unknown hard requirements block release. No experimental path in production; even a development trial requires explicit approval, eligible test devices and test data only.

## Preserve boundaries

Require scoped permission for machine inspection, live runs, downloads, installation, new services, network or policy changes, consequential packaging changes or release. Do not request the same permission twice. Offer a manual alternative using redacted target versions, manifests and existing traces. Keep private material out of documentation queries. Check any available relevant companion's origin, version, permissions and scope before relying on it. If absent or denied, continue locally or identify the missing evidence; never install or bypass restrictions.

Keep local-only data local, including history, retrieval, embeddings, tools and diagnostics. A loopback endpoint is not proof. No cloud request construction or transfer without current explicit authorization for the entire payload and destination. Denial, cancellation and safety refusals are terminal. Never duplicate live traffic for comparison. Never splice streams or replay uncertain tool effects.

## Change and prove

Map each required change to files, test, rollback owner and trigger: e.g., one new critical error stops rollout. If the destination conflicts with a hard limit, report the blocker; don't substitute or restore an excluded provider.

Check an independent manifest per architecture: verify unpacked assets, staging scratch and rollback space, peak memory at supported concurrency and redistribution rights. Reject partial upgrades pairing new processors or labels with old weights. Preserve unaffected targets.

Use the [migration guide](references/migration.md) for contract tests, interrupted operations, indexes and release checks. For a matching stack only, load the [worked transitions](references/transitions.md) for Ollama to Foundry Local or standalone ONNX Runtime to Windows ML. Pin the baseline, isolate the adapter behind a reversible switch and preserve other platforms. Bind each operation to one route and compatible state. Test old, new and restored builds with safe inputs. Require real installed output, cancellation, recovery, comparable quality and performance, and evidence for any placement claim. Preserve rollback assets without restoring revoked access.

Report the decision and scope, strongest alternative and switch condition, changes, measured results versus assumptions, failure and recovery, remaining risks and shortest project-specific next check. If no target is available, finish safe work and label live claims unverified. Stop at the requested deliverable.
