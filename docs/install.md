# Try the preview in a project

Start with a non-sensitive sample repository. Choose **one** route for a host. Installing both a plugin and a standalone copy can produce duplicate or shadowed instructions. Review the Markdown and scripts, keep the host's approval settings, and avoid committing local configuration into a shared project without review. The project contains no model weights, hooks, agent services or MCP configuration.

## Choose an installation method

On Windows with a trusted checkout, use the [CLI](cli.md) or the underlying [project manager](project-manager.md) for previews and rollback history. For a manual copy use the ZIP instructions below. Choose one method for each installation. The manager refuses an existing unmanaged copy, even if its files match. Never move or delete local edits just to pass Doctor.

## Choose the right ZIP

Run `pwsh -NoProfile -File tools/package-all.ps1` from a clean committed checkout. Check the five archives together from that checkout:

```powershell
pwsh -NoProfile -File tools/verify-release.ps1 -Directory dist/0.59.0-preview.1 -ConsistencyOnly
```

An adjacent checksum detects accidental change. For an independently supplied release, replace `-ConsistencyOnly` with `-ExpectedListHash <trusted SHA-256 of SHA256SUMS>`. Obtain that digest through a separate trusted channel before extracting. This verifies bytes, not publisher rights.

| Filename before `-0.59.0-preview.1.zip` | Contains | Extract to |
|---|---|---|
| `windows-local-ai` | Orchestrator, product guides, integration and verification notes, optional diagnostic | One host's project skill parent below |
| `windows-local-ai-verify` | Diagnosis workflow, worksheet and optional arithmetic script | Same parent, in its own folder |
| `windows-local-ai-migrate` | Switching and rollback workflow | Same parent, in its own folder |
| `windows-local-ai-plugin` | `windows-local-ai/plugin.json`, Claude manifest and three skills | A fresh plugin staging directory; load its `windows-local-ai` child |
| `windows-local-ai-catalog` | Three hidden catalog directories and `plugins/windows-local-ai/` | A fresh catalog root; keep hidden directories and relative paths together |

The standalone ZIP already includes the skill ID folder. Check for exactly one folder level between `skills` and `SKILL.md`. The plugin ZIP and catalog ZIP are **not** standalone skill ZIPs.

## Project-local folders

For a standalone skill, copy the selected complete folder under the appropriate parent. Do not put a nested plugin tree there. Paths below were checked against published documentation on 2026-12-21. In [local lifecycle checks](host-lifecycle.md) both clients listed a skill even when its guide was missing. Confirm the active path and compare the complete folder with the trusted checkout of the matching version. Then start a fresh conversation.

For example, from this checkout in PowerShell, choose an existing project you control. This example installs the main skill for OpenCode. Skip it when using a plugin.

```powershell
$project = 'C:\Projects\MyApp'   # change this first
$id = 'windows-local-ai'
$parent = Join-Path (Resolve-Path -LiteralPath $project -ErrorAction Stop).Path '.opencode/skills'
if (Test-Path -LiteralPath (Join-Path $parent $id)) { throw 'Review the existing skill first.' }
Expand-Archive -LiteralPath "dist/0.59.0-preview.1/$id-0.59.0-preview.1.zip" -DestinationPath $parent -ErrorAction Stop
pwsh -NoProfile -File tools/verify-installed.ps1 -Folder (Join-Path $parent $id)
```

| Surface | Parent | Recovery check |
|---|---|---|
| [Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-skills) | `.github/skills/` | Inspect `/skills list`, verify origin and reload or restart. |
| [VS Code Copilot](https://code.visualstudio.com/docs/agent-customization/agent-skills) | `.github/skills/` | Check the active harness and Agent Customizations. A different harness may have different discovery roots. |
| [Visual Studio Copilot](https://learn.microsoft.com/visualstudio/ide/copilot-agent-skills?view=visualstudio) | `.github/skills/` | Verify the supported version, agent mode and activation notice. |
| [GitHub cloud agent](https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/add-skills) | `.github/skills/` | Requires separately approved tracked instructions in the evaluated revision. Never assume access to the desktop or local hardware. |
| [Claude Code](https://code.claude.com/docs/en/skills) | `.claude/skills/` | Check `/skills` and try `/windows-local-ai` when installed standalone. |
| [Codex](https://developers.openai.com/codex/skills) | `.agents/skills/` | Check `/skills`, then `$windows-local-ai`. Inspect ancestor scopes and which source won. |
| [OpenCode](https://opencode.ai/docs/skills/) | `.opencode/skills/` | Ask for `windows-local-ai` by name. Check permission, discovery root and resource reads. Use portable folders, not an executable plugin. |

For another compatible host, verify its documented discovery root and permissions first. Do not infer compatibility from the manifest alone.

## Local plugin trials

Run only in a host you control with approval for installation or registration. For collaborative use, prefer the project-folder route until plugin testing is complete. The catalog directories are `.github/plugin`, `.claude-plugin` and `.agents/plugins`. The name `windows-local-ai-preview` identifies the catalog; `windows-local-ai` identifies the plugin.

- **[Claude Code](https://code.claude.com/docs/en/plugins/create):** For one session, run `claude --plugin-dir ./plugins/windows-local-ai` from the source or extracted catalog root. A namespaced command may appear as `/windows-local-ai:windows-local-ai`. For an installed workflow, follow [marketplace instructions](https://code.claude.com/docs/en/plugin-marketplaces) using the catalog root.
- **[Copilot CLI](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/plugins-finding-installing):** Register the extracted local catalog directory with `copilot plugin marketplace add <catalog-directory>`, then `copilot plugin install windows-local-ai@windows-local-ai-preview`. Respect organizational allowlists. Verify plugin and skill listings separately.
- **[Codex](https://developers.openai.com/codex/plugins/build):** Use `codex plugin marketplace add <catalog-directory>` where supported, then find the local source in the plugin directory and explicitly install the plugin. Registration does not imply activation.

The standalone scripts are optional. Inventory needs separate permission for device inspection and `-Inspect`. The verification calculator reads only a specified, reviewed local sample file. Use the manual alternatives if scripting is unavailable. Do not change execution policy to make a check pass.

## Verify, update or remove

1. Ask an advice-only question without naming a skill. For the main entry, try “How could this app describe an image offline?” For Verify, try “Our existing local tagger is slow. How can I tell which device ran it?” For Migrate, try “Should we switch our working offline summarizer from Ollama to Foundry Local?” Check which source was read. Then try an explicit request **in another session**. Check an unrelated request such as sorting filenames; no provider change should appear.
2. If missing, verify folder depth, file case, selected host mode, project trust, disabled instructions and duplicate names. A blocked script does not prevent manual reasoning. Never disable a safety control to force discovery.
3. Before updating, compare the new files and version to the installed copy and preserve local edits. Stage a verified copy separately. Replace only the intended folder or update through the same host manager. Restart and repeat the checks. Restore the previous reviewed version on regression.
4. To remove a standalone install, remove only the specific copy you added after checking for changes. For managed plugins uninstall through the host first, then remove the catalog only if unused. End a `--plugin-dir` trial by exiting that session. Confirm in a fresh session. Library dependencies and model caches of a generated application remain separate.
