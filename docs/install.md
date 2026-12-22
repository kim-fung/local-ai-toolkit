# Try the preview in a project

Start with a non-sensitive sample repository. Choose **one** route for a host. Installing both a plugin and a standalone copy can produce duplicate or shadowed instructions. Review the Markdown and scripts, keep the host's approval settings, and avoid committing local configuration into a shared project without review. The project contains no model weights, hooks, agent services or MCP configuration.

## Choose an installation method

The GitHub repository is `kim-fung/local-ai-toolkit`. Skill, plugin and catalog IDs and ZIP filenames still use `windows-local-ai` for compatibility. [Existing checkouts and skills](upgrade.md#existing-checkouts-and-skills) explains the change.

Use PowerShell 7.4+ on Windows at the root of a [trusted checkout](../README.md#try-offline-search-without-a-model). The skill supplies instructions, not the CLI or a model. Choose **one** method for `windows-local-ai`:

- **Managed:** Follow the commands below. No manual copying or ZIP is needed. The [project manager](project-manager.md) tracks changes for rollback.
- **Manual:** Skip the manager. Follow [project-local folders](#project-local-folders) and verify with `tools/verify-installed.ps1`. You maintain your own backup.

The manager refuses an unmanaged folder even when its files match. Preserve existing edits and check for other copies before proceeding. [Plugin trials](#local-plugin-trials) are a separate alternative, not an extra installation step.

### Managed installation

Choose an existing sample project on a local fixed drive. Replace the path below. Use `OpenCode`, `Claude`, `Codex` or `Copilot`. In `./winai agents` commands, `VSCode` and `VisualStudio` are aliases for `Copilot`: all three use the same `.github/skills/` folder and history. Install once.

```powershell
$project = 'C:\work\Reader'
./winai agents install --project $project --host-name VSCode
```

Check the source, destination and history paths. Keep `.windows-local-ai/` private and out of source control. If approved, replace `ID` with the 64 characters following `Plan ID:` in that preview. If the plan is stale, preview again and review what changed. Older commands using `--apply` alone still work but skip the comparison with your preview.

```powershell
./winai agents install --project $project --host-name VSCode --apply --expected-plan ID
./winai agents verify --project $project --host-name VSCode
```

Verification compares the installed files with managed history and the checkout. It does not start the editor. Continue to [verify, update or remove](#verify-update-or-remove), **not** the manual instructions.

## Choose the right ZIP

The full source ZIP includes the CLI, SDK sources, documentation, starters, skills and application examples. It has no `.git` history. Run the demo and create starters from its extracted root. To install a skill manually from it, skip packaging and follow [project-local folders](#project-local-folders). The five archives below are separate maintainer builds, each with a smaller payload. None is a substitute for the complete source archive.

Run `pwsh -NoProfile -File tools/package-all.ps1` from a clean committed checkout. Check the five archives together from that checkout:

```powershell
pwsh -NoProfile -File tools/verify-release.ps1 -Directory dist/1.0.0-beta.1 -ConsistencyOnly
```

An adjacent checksum detects accidental change. For an independently supplied release, replace `-ConsistencyOnly` with `-ExpectedListHash <trusted SHA-256 of SHA256SUMS>`. Obtain that digest through a separate trusted channel before extracting. This verifies bytes, not publisher rights.

| Filename before `-1.0.0-beta.1.zip` | Contains | Extract to |
|---|---|---|
| `windows-local-ai` | Orchestrator, product guides, integration and verification notes, optional diagnostic | One host's project skill parent below |
| `windows-local-ai-verify` | Diagnosis workflow, worksheet and optional arithmetic script | Same parent, in its own folder |
| `windows-local-ai-migrate` | Switching and rollback workflow | Same parent, in its own folder |
| `windows-local-ai-plugin` | `windows-local-ai/plugin.json`, Claude manifest and three skills | A fresh plugin staging directory; load its `windows-local-ai` child |
| `windows-local-ai-catalog` | Three hidden catalog directories and `plugins/windows-local-ai/` | A fresh catalog root; keep hidden directories and relative paths together |

The standalone ZIP already includes the skill ID folder. Check for exactly one folder level between `skills` and `SKILL.md`. The plugin ZIP and catalog ZIP are **not** standalone skill ZIPs.

**Optional offline rehearsal on Windows:** From the clean checkout, run `pwsh -NoProfile -File tools/test-archive-adoption.ps1`. It builds and checks its own release, then extracts all three standalone skills into a disposable project's `.opencode/skills/` folder. It verifies the files including `LICENSE` and `NOTICE.md`, checks that managed installation refuses manual copies and confirms that verification detects changed and missing files. It cleans up without starting a host. This checks the folder layout, not host discovery.

## Project-local folders

For a standalone skill, copy the selected complete folder under the appropriate parent. Do not put a nested plugin tree there. Paths below were checked against published documentation on 2026-12-21. In [local lifecycle checks](host-lifecycle.md) both clients listed a skill even when its guide was missing. Confirm the active path and compare the complete folder with the trusted checkout of the matching version. Then start a fresh conversation.

**Manual only.** For OpenCode, copy the complete [windows-local-ai folder](../plugins/windows-local-ai/skills/windows-local-ai) to an unused `C:\work\Reader\.opencode\skills\windows-local-ai` in your sample project. Keep the scripts, references, license and notices together. Replace the path and check the copy from the matching toolkit checkout:

```powershell
./tools/verify-installed.ps1 -Folder 'C:\work\Reader\.opencode\skills\windows-local-ai'
```

**Alternatively**, if using a verified standalone ZIP instead of copying the source folder, extract and verify it as follows. Do not extract over another copy.

```powershell
$project = 'C:\Projects\MyApp'   # change this first
$id = 'windows-local-ai'
$parent = Join-Path (Resolve-Path -LiteralPath $project -ErrorAction Stop).Path '.opencode/skills'
if (Test-Path -LiteralPath (Join-Path $parent $id)) { throw 'Review the existing skill first.' }
Expand-Archive -LiteralPath "dist/1.0.0-beta.1/$id-1.0.0-beta.1.zip" -DestinationPath $parent -ErrorAction Stop
pwsh -NoProfile -File tools/verify-installed.ps1 -Folder (Join-Path $parent $id)
if ($LASTEXITCODE) { throw 'Review the extracted files before continuing.' }
```

For either companion, repeat the same steps with `$id` set to `windows-local-ai-verify` or `windows-local-ai-migrate`. Each verified folder is a sibling, not a subfolder of `windows-local-ai`.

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

### Managed copies

From the toolkit root, reuse `$project` and the host from [managed installation](#managed-installation). Choose **one** action below. Each command previews only. Review the proposed changes, then repeat just that command with `--apply --expected-plan ID`, replacing `ID` with the Plan ID for that action.

```powershell
./winai agents update --project $project --host-name VSCode
./winai agents rollback --project $project --host-name VSCode
./winai agents uninstall --project $project --host-name VSCode
```

- **Update** uses the current checkout, not a download. Review the revision first. After applying, run `./winai agents verify --project $project --host-name VSCode`.
- **Rollback** reverses the last applied change, including an install or uninstall. Check the destination fingerprint: `absent` means removal. A second rollback reverses the first. [Verify restored files](project-manager.md#verify-a-rollback) from the matching checkout.
- **Uninstall** moves the managed copy to history, leaving siblings and backups intact. Empty parent folders can remain. Expect removal confirmation and a nonzero “not installed” result from `agents verify`.

### Host checks and manual maintenance

1. Ask an advice-only question without naming a skill. For the main entry, try “How could this app describe an image offline?” For Verify, try “Our existing local tagger is slow. How can I tell which device ran it?” For Migrate, try “Should we switch our working offline summarizer from Ollama to Foundry Local?” Check which source was read. Then try an explicit request **in another session**. Check an unrelated request such as sorting filenames; no provider change should appear.
2. If missing, verify folder depth, file case, selected host mode, project trust, disabled instructions and duplicate names. A blocked script does not prevent manual reasoning. Never disable a safety control to force discovery.
3. For a **manual** update, preserve local edits and back up the previous folder outside discovery paths. Replace only the intended folder and repeat [manual verification](#project-local-folders) against the new checkout. Restore your backup on regression. To uninstall manually, remove only your reviewed copy.
4. For plugins, uninstall through the host first, then remove the catalog only if unused. End a `--plugin-dir` trial by exiting that session. Confirm removal in a fresh session. Library dependencies and model caches of a generated application remain separate.
