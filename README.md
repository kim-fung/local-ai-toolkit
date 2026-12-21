# windows-local-ai

**Standalone skill preview · Independent project**

Ask your coding agent to choose, integrate and verify on-device AI in a Windows or cross-platform app. Start with a feature request, an existing model or a performance problem.

> Add on-device image understanding to my Electron application, using hardware acceleration wherever available.

For example, if the app needs alt text, the agent should check whether the description captures the scene. A classifier returning “dog” would miss the difference between a dog sleeping on a sofa and one catching a frisbee.

The skill favors **Windows ML (WinML), Foundry Local and Windows AI APIs** when they fit comparably well. It respects explicit provider choices, keeps a working implementation when migration has no clear benefit, and recommends alternatives where warranted. It does not grant tool permissions or install an inference runtime.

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

Look for a recommendation with a reason, a relevant alternative, and a clear distinction between measured results and open checks. The skill can guide edits when requested. Its optional PowerShell 7 inventory collects nothing unless explicitly invoked with `-Inspect`. It reports coarse hardware and runtime hints only; it cannot prove execution placement.

## Preview limits and local checks

From a clean checkout, with PowerShell 7 and Git:

```powershell
pwsh -NoProfile -File tools/check-skill.ps1
pwsh -NoProfile -File tools/package-skill.ps1
```

The first command tests an isolated copy and the no-consent path. Add `-CheckInventory` only with permission for local inspection; it includes simulated failures and a real local check. The second builds `dist/windows-local-ai-preview.zip` from committed skill files, checks each extracted file against the working tree and refuses to overwrite an existing archive. Use `-Destination` with another ZIP path for a subsequent build. See [authoring standards](docs/authoring.md).
