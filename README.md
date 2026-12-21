# windows-local-ai

**0.5.0-preview.1 · Independent project · Local preview**

Ask your coding agent to choose, integrate and verify on-device AI in a Windows or cross-platform app. Start with a feature request, an existing model or a performance problem.

> Add on-device image understanding to my Electron application, using hardware acceleration wherever available.

The first decision is the output: captions, text, labels or locations. For alt text, a classifier returning “dog” would miss the difference between a dog sleeping on a sofa and one catching a frisbee. If the app already has an unfinished alt-text action, the agent should start from that clue.

The skill favors **Microsoft Foundry on Windows — Windows ML (WinML), Foundry Local and Windows AI APIs** when they fit comparably well. It respects explicit provider choices, keeps a working implementation when migration has no clear benefit, and recommends alternatives where warranted. It does not grant tool permissions or install an inference runtime.

## Choose a starting point

| I want to… | Start with | Example |
|---|---|---|
| Add a feature or choose an approach | [windows-local-ai](plugins/windows-local-ai/skills/windows-local-ai/SKILL.md) | “Let me search my notes by meaning, even offline.” |
| Check an existing integration | [windows-local-ai-verify](plugins/windows-local-ai/skills/windows-local-ai-verify/SKILL.md) | “Which parts of this model actually ran on the NPU?” |
| Evaluate, implement or reverse a switch | [windows-local-ai-migrate](plugins/windows-local-ai/skills/windows-local-ai-migrate/SKILL.md) | “Would replacing Ollama help? Keep Linux working and show how to roll back.” |

**Start with the first folder if unsure.** It works without companions. For all three, use the [plugin or local catalog instructions](docs/install.md). The specialists are separately packaged preview candidates. Their incremental benefit is still being evaluated.

## Try it in a project

Copy the entire [windows-local-ai folder](plugins/windows-local-ai/skills/windows-local-ai) into **one** project skill directory. Keep `SKILL.md`, `references/` and `scripts/` together. If using a locally built ZIP, extract it into the parent directory in the table; the ZIP already includes `windows-local-ai/`.

| Host | Project skill parent | Resulting entry |
|---|---|---|
| [GitHub Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-skills) | `.github/skills/` | `.github/skills/windows-local-ai/SKILL.md` |
| [Claude Code](https://code.claude.com/docs/en/skills) | `.claude/skills/` | `.claude/skills/windows-local-ai/SKILL.md` |
| [Codex](https://developers.openai.com/codex/skills) | `.agents/skills/` | `.agents/skills/windows-local-ai/SKILL.md` |
| [OpenCode](https://opencode.ai/docs/skills/) | `.opencode/skills/` | `.opencode/skills/windows-local-ai/SKILL.md` |

**Start with advice only:**

> Use windows-local-ai. Inspect this project and recommend how to add local image descriptions. Keep existing platforms working. Explain offline setup and how you would verify acceleration. Don't change files or download anything.

| Product | Another prompt to try |
|---|---|
| [Windows ML](plugins/windows-local-ai/skills/windows-local-ai/references/windows-ml.md) | “Our ONNX classifier runs on CPU. How can we test whether the NPU improves latency at the same accuracy?” |
| [Foundry Local](plugins/windows-local-ai/skills/windows-local-ai/references/foundry-local.md) | “Can we summarize private notes offline after one approved download? What else must be provisioned?” |
| [Windows AI APIs](plugins/windows-local-ai/skills/windows-local-ai/references/windows-ai-apis.md) | “Add text copying to my WPF receipt viewer. Keep it usable on laptops without an NPU.” |

Look for a recommendation with a reason, a relevant alternative, and a clear distinction between measured results and open checks. The skill can guide edits when requested. Its optional PowerShell 7 inventory collects nothing unless explicitly invoked with `-Inspect`. It reports coarse hardware and runtime hints only; it cannot prove execution placement.

## Try a focused example

- [Classify RGB swatches](examples/windows-ml-smoke/README.md) with a small synthetic ONNX graph and approved cached Windows ML libraries. Compare channel order, scores and labels against independent arithmetic.
- [Check an x64 and Arm64 rollout](examples/deployment-preflight/README.md) for incompatible assets, update space, rights and offline rollback using fictional manifests.
- [Compare two streaming routes](examples/performance-lab/README.md) on quality, failures, first-token delay, throughput and peak memory with synthetic measurements.
- [Draft an image description](examples/windows-ai-operations/README.md) using a Windows AI adapter with simulated readiness, cancellation and moderation tests.
- [Summarize two synthetic notes](examples/foundry-local-notes/README.md) with an offline test double and a separate, unverified Foundry Local adapter.
- [Connect desktop OCR](examples/desktop-ocr/README.md) to a WPF view while keeping cancel, retry and copy state consistent.
- [Handle streaming failure and rollback in .NET](examples/dotnet-local-pipeline/README.md) using synthetic providers.
- [Cancel obsolete Electron captions](examples/electron-image-service/README.md) with a real child process and a synthetic caption runtime. The optional model adapter still needs target testing.
- [Follow a framework recipe](docs/frameworks.md) for WPF, WinUI, WinForms, MAUI, Electron, Tauri, Flutter, Python or native C++.

## Preview limits and local checks

From a clean checkout, with PowerShell 7 and Git:

```powershell
pwsh -NoProfile -File tools/test-all.ps1 -SkipExamples
pwsh -NoProfile -File tools/package-all.ps1
```
