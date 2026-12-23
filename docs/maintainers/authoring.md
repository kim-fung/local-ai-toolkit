# Authoring local-ai-toolkit skills

The installation unit is a single folder under `plugins/local-ai-toolkit/skills/`. Use the [Agent Skills specification](https://agentskills.io/specification). Author for a developer with a real request and no access to this repository.

## Before adding an entry

Define the independent request and its acceptance evidence. Check upstream instructions, tests, license, freshness and owner. Add a reference when only implementation details differ. For a new entry require direct-use value, no loss on unrelated requests, a maintainer, and a comparison against the simpler approach. Keep one accountable owner when a request spans verification, migration and integration.

## Writing contract

- Use lowercase hyphenated names matching their directories. The preview checker intentionally accepts a narrow YAML subset: `name` then a one-line plain `description` with a positive trigger and “Not for” exclusion. Limit descriptions to 300 characters. `tools/test-context.ps1` budgets 675 words for the main entry, 700 per specialist, 1,550 per guide and 2,200 for an entry plus its longest guide. These whitespace counts are review budgets. Actual token use depends on the host and files loaded.
- Make advice, diagnosis and edits distinguishable. Use observable outcomes, exclusions and one consequential question at a time. Keep hard eligibility and consent in the entry. Give changes, achieved results, failure recovery and remaining checks in plain language.
- Use direct inline Markdown links to the folder's own references and scripts. No parent paths, dependency on another skill, chained local references, automatic installers, host-only macros or evaluator artifacts. Keep external sources HTTPS, authoritative, dated and version-scoped. Review channel, variant, region, identity, model terms and native dependencies after changes.
- A reusable script must explain scope, require explicit permission before inspection, work without elevation or network, minimize output, report unknowns and have a manual alternative. Never report an accelerator as used based on inventory. Do not include private prompts, hardware IDs, expected answers, trial labels or evaluation-specific routing.
- Add a positive example, a counterexample changing one requirement and an unrelated negative control. Describe the failure signal and the condition for retesting. When provider support changes, refresh the evidence and affected cases together. A Microsoft recommendation cannot substitute for measured application correctness.

## Local verification

Run `pwsh -NoProfile -File tools/check-skill.ps1`. Keep the reviewed file allowlist in `tools/collection.ps1` in sync with intentional package changes. The test performs static checks and mutates only disposable copies. Direct `tools/test-inventory.ps1` checks the no-consent path; both partially mocked and live inspection require `-Inspect`, since even mocked sources could read platform metadata. Test packaging changes with `tools/test-packages.ps1` after committing the intended payload. `tools/package-all.ps1` is the canonical builder; `tools/package-skill.ps1` copies its checked entry archive for compatibility. Never run optional scripts just because an agent can read them.

Use an ISO review date (`YYYY-MM-DD`) before any dated release examples in each reference. The maintenance script checks the **first** ISO date. New files need a direct entry link and an explicit allowlist change. Use a release tag or revision for code signatures, pair moving Learn pages with a checked build, and mark other versions unverified. Keep ordinary guidance out of scripts; use executable helpers only for deterministic operations with a manual alternative.

Open the extracted directory in isolation and try the [example prompts](../../README.md#try-it-in-a-project). Record whether the host chose the skill unaided or you supplied it directly. Keep directly supplied guidance, observed activation, builds, output quality, placement, performance and human acceptance separate. Document the protocol, inputs and grading rules before making comparative claims.
