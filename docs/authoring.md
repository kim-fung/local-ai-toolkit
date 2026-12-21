# Authoring windows-local-ai skills

The installation unit is a single folder under `plugins/windows-local-ai/skills/`. Use the [Agent Skills specification](https://agentskills.io/specification). Author for a developer with a real request and no access to this repository.

## Writing contract

- Use lowercase hyphenated names matching their directories. The preview checker intentionally accepts a narrow YAML subset: `name` then a one-line plain `description` with a positive trigger and “Not for” exclusion. Local limits: 300 description characters, 900 whitespace-delimited words for the entry. These are project budgets, not platform guarantees.
- Make advice, diagnosis and edits distinguishable. Use observable outcomes, exclusions and one consequential question at a time. Keep hard eligibility and consent in the entry. Give changes, achieved results, failure recovery and remaining checks in plain language.
- Use direct inline Markdown links to the folder's own references and scripts. No parent paths, dependency on another skill, chained local references, automatic installers, host-only macros or evaluator artifacts. Keep external sources HTTPS, authoritative, dated and version-scoped. Review channel, variant, region, identity, model terms and native dependencies after changes.
- A reusable script must explain scope, require explicit permission before inspection, work without elevation or network, minimize output, report unknowns and have a manual alternative. Never report an accelerator as used based on inventory. Do not include private prompts, hardware IDs, expected answers, trial labels or evaluation-specific routing.
- Add a positive example, a counterexample changing one requirement and an unrelated negative control. Describe the failure signal and the condition for retesting. When provider support changes, refresh the evidence and affected cases together. A Microsoft recommendation cannot substitute for measured application correctness.

## Local verification

Run `pwsh -NoProfile -File tools/check-skill.ps1`. Keep its reviewed file allowlist in sync with intentional package changes. The test performs static checks and mutates only disposable copies. Direct `tools/test-inventory.ps1` checks the no-consent path; both partially mocked and live inspection require `-Inspect`, since even mocked sources could read platform metadata. Test any packaging change with `tools/package-skill.ps1` from a committed revision and a new output path. Never run optional scripts just because an agent can read them.
