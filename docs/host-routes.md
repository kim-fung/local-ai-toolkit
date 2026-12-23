# Choose a project skill route

Use `./lait agents list` to find a host and `./lait agents check --host-name VSCode` to see what to verify. Omit the name to compare all hosts. These commands print offline guidance. They do not scan a project or profile, detect versions, launch a host, make network requests or install anything. Success means the route is listed, not that it works on your machine.

## Do I need a host?

No. In a trusted toolkit checkout, `./lait plan search --project 'C:\work\Reader'` is a [CLI](cli.md) dry run without project access. In an app repository with only a skill, ask for the same plan in prose. Do not assume `./lait` in the current directory belongs to the toolkit. For an optional handoff, confirm the trusted checkout and show the exact command, working directory and expected effect. Ask before running it. If declined or unavailable, continue with written guidance.

Treat `--inspect-project` and `add search --integrate --plan` as project reads requiring permission. The latter previews an adapter for eligible projects; it does not connect the caller. A plan ID is not consent to apply changes, launch the app or run inference.

## Which folder should I use?

Paths are relative to the project. The **manager name** selects a folder, not an integration with a running editor. `./lait agents install`, `verify`, `update`, `rollback` and `uninstall` accept `VSCode` and `VisualStudio` as aliases for `Copilot`. All three share one folder and history. Install once, then check each surface separately. When calling `tools/manage-project.ps1` directly, use the manager name.

| Check name and vendor reference | Project parent | Manager name | What to check in an approved session |
|---|---|---|---|
| `Copilot` · [GitHub Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-skills) | `.github/skills/` | `Copilot` | Inspect `/skills list` and confirm the selected project copy. A CLI listing says nothing about editor activation. |
| `VSCode` · [VS Code Copilot](https://code.visualstudio.com/docs/agent-customization/agent-skills) | `.github/skills/` | `Copilot` | In Agent Customizations, check which harness is active and whether it sees this workspace skill. |
| `VisualStudio` · [Visual Studio Copilot](https://learn.microsoft.com/visualstudio/ide/copilot-agent-skills?view=visualstudio) | `.github/skills/` | `Copilot` | Visual Studio 2026 version 18.5 or later, Copilot subscription and agent mode. Look for activation in chat. Check for copies in `.claude/skills/` and `.agents/skills/` too. |
| `OpenCode` · [OpenCode](https://opencode.ai/docs/skills/) | `.opencode/skills/` | `OpenCode` | Check skill permissions. Request the skill by name and verify which guide it reads. Use the portable folder, not an executable plugin. |
| `Claude` · [Claude Code](https://code.claude.com/docs/en/skills) | `.claude/skills/` | `Claude` | Inspect `/skills`. Try `/local-ai-toolkit` for a standalone copy. Plugin commands can be namespaced. |
| `Codex` · [Codex](https://developers.openai.com/codex/skills) | `.agents/skills/` | `Codex` | Check `/skills` from the intended working directory, including ancestor scopes. Try `$local-ai-toolkit` and verify the origin. |
| `Cursor` · [Cursor](https://cursor.com/docs/skills) | `.cursor/skills/` | Manual candidate | Confirm project skills in the installed build. Keep the skill folder intact rather than translating it into a rule. |
| `Windsurf` · [Windsurf Cascade](https://docs.windsurf.com/windsurf/cascade/skills) | `.windsurf/skills/` | Manual candidate | Confirm the workspace path and skill availability in Cascade. Do not substitute a workflow. |
| `Gemini` · [Gemini CLI](https://geminicli.com/docs/cli/skills/) | `.gemini/skills/` | Manual candidate | Confirm the workspace path, trust requirements and skill enablement. Stop if policy blocks the skill. |

**Observed:** In the [0.14 lifecycle checks](maintainers/host-lifecycle.md), Copilot CLI 1.0.114-0 and OpenCode 2.6.6 discovered temporary project copies. Both still listed a skill with a missing guide. No prompt was sent. A later [Copilot CLI 1.0.126 trial](compatibility.md#can-my-agent-read-the-skill) did activate all three skills from ordinary requests. **Untested:** the other seven surfaces, and activation on every surface except that one. No host was run for this matrix.

### Documentation coverage (2026-12-21)

- **Direct check:** The Visual Studio article above and [release notes](https://learn.microsoft.com/visualstudio/releases/2026/release-notes#april-update-1850) document the project roots and chat activation indicator. This does not establish equivalent behavior in VS Code or the CLI.
- **Partial:** [Microsoft's Cursor integration guide](https://learn.microsoft.com/azure/databricks/ai-gateway/coding-agent-cursor#add-skills) mentions the Cursor path, not support by this manager. The [Copilot CLI changelog](https://github.com/github/copilot-cli/blob/main/changelog.md) excerpt available for added directories did not establish the default project path. The older CLI observation above is narrower than a current support claim.
- **Not refreshed:** For Copilot CLI, VS Code, OpenCode, Claude Code and Codex, use the [prior installation review](install.md) as context and confirm current discovery and invocation in the linked vendor guides. Cursor, Windsurf and Gemini are manual leads only; their vendor paths and trust rules still need confirmation. An [Agent Skills](https://agentskills.io/specification) folder is not proof of host support.

## Check the copy, then the behavior

1. Choose **one route** in a trusted sample project: [managed installation](install.md#managed-installation) with `./lait agents verify`, **or** [manual installation](install.md#project-local-folders) with `./tools/verify-installed.ps1 -Folder` pointing at the installed skill. Never install both. Use the [same route for updates and removal](install.md#verify-update-or-remove).
2. Expect `<parent>/local-ai-toolkit/SKILL.md`, with YAML `name` matching the directory and a `description` explaining when to use it. Preserve relative references and scripts. Do not mix standalone and plugin copies. The format alone does not standardize discovery, permissions or invocation.
3. With separate approval for host use, start a fresh conversation. First try “How can my Windows reader summarize synthetic notes offline? Advice only.” Then explicitly request `local-ai-toolkit` in another conversation. Check the active source and guide read, not just the answer. An unrelated request such as “Alphabetize these three labels” should not activate it. If the host hides the source, record it as unknown.
4. Record the version, harness, revision, route and observed results separately. Do not send private inputs or grant inventory, script execution, downloads or model access for this check. Local app inference does not guarantee a local coding agent.
