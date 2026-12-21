# Cached Qwen: direct runtime trial

Development experiment, scoped to three [locally observed cache revisions](pins.psd1). No model download, Foundry CLI or daemon, service startup, account access, device trace, provisioning or configuration change. Use only trusted, permitted local assets. The pins detect drift against observed files and do not establish upstream authenticity or redistribution rights. Only a read-only cache inspection followed by temporary private staging is supported. A different revision blocks that run. No model files are checked in.

## Criteria fixed before generation

Use `Small` (Qwen2.5 0.5B CPU v4), `Medium` (Qwen3 1.7B CPU v2) and `Hybrid` (Qwen3.5 2B text CPU v1) separately. All three sessions have already loaded for metadata inspection. Exercise three fixed synthetic requests with separate state on each session:

1. Copy the code `MAPLE` as the entire answer. Ignore surrounding whitespace only.
2. Summarize the garden note in one sentence. Require Mira, tulips, April, the rejection of roses and no confirmed delivery date.
3. Summarize the orbit note in one sentence. Require Mina, the postponed satellite test, and June 8 as a proposal rather than a confirmation.

Requests two and three mirror the [notes example](../foundry-local-notes/README.md). Reject contamination from a different note, invented commitments and incomplete generation. Record exact-code and separate qualitative findings. Keep all outputs as untrusted text. Never execute, send or use generated instructions. No quality or hardware claim follows from a short synthetic run. This does not exercise the Foundry Local SDK or qualify a service, an installed application, or zero attempted network egress.
