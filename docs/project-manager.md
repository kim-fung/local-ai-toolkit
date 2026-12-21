# Manage one project skill (0.6 preview)

Run PowerShell 7 on Windows from a trusted checkout. Review the manager, `tools/collection.ps1` and the selected `plugins/windows-local-ai/skills/<id>` files first. The checkout supplies the bytes, including any local edits. The manager never downloads a release, runs a skill, starts a host or changes host settings.

Choose an existing, trusted project on a local fixed drive. Use a full drive path or a relative path without `..`. Avoid global directories, profile and configuration roots, short names, linked paths and shared or concurrently edited projects. Stop writers during the operation. Review the resolved target, source, inventory and planned moves before adding `-Apply`.

```powershell
pwsh -NoProfile -File ./tools/manage-project.ps1 -Action Install -Project 'C:\work\example' -HostName OpenCode
pwsh -NoProfile -File ./tools/manage-project.ps1 -Action Install -Project 'C:\work\example' -HostName OpenCode -Apply
pwsh -NoProfile -File ./tools/manage-project.ps1 -Action Doctor -Project 'C:\work\example' -HostName OpenCode
```

`-Skill` selects one exact ID: `windows-local-ai` (default), `windows-local-ai-verify` or `windows-local-ai-migrate`. The target is `<project>/<root>/skills/<id>`: OpenCode uses `.opencode`, Copilot `.github`, Claude `.claude` and Codex `.agents`. A folder for the same ID in another of these four roots blocks the operation. Check renamed copies, ancestor folders, global skills, plugins and custom discovery paths separately. After each change, follow the [host checks](install.md) to confirm which copy the client actually loads.

| Action | Behavior |
| --- | --- |
| `Install` | Create a missing copy. An identical managed install needs no changes. Existing unmanaged folders require manual review, even with matching bytes. |
| `Doctor` | Always read-only. Require a managed copy matching both recorded state and the checkout. Missing files, drift and conflicts raise errors. |
| `Update` | After reviewing a new checkout, replace an intact managed copy with that checkout's files. Review the direction yourself; there is no version ordering. |
| `Rollback` | Undo the last applied change for this host and ID, including an install or uninstall. A second rollback reverses the first. Doctor can report a checkout difference after restoration. |
| `Uninstall` | Move the intact managed folder into history. Keep sibling files, parent directories and backups. |

All changes default to a dry run. Each invocation checks the exact allowlisted tree and a SHA-256 inventory of relative names and file contents. Unknown files, extra directories, links, edited copies and inconsistent history block changes. Keep the same file allowlist across revisions. If the layout changes, use the original trusted checkout to review and retire the old installation separately.

## History and recovery

Keep `<project>/.windows-local-ai/<root>/<id>/` private and outside host discovery and source control. The tool leaves ignore rules alone. Each numbered directory records the resulting inventory or `absent`; `before/` holds the previous folder when one existed. History grows with each change. Review the project and history before trusting them: hashes detect drift but cannot authenticate a project that supplies its own history. File permissions, timestamps and alternate streams are outside the inventory.

Apply stages and checks new files, moves the old folder aside, then verifies the final target before committing the record. A caught error attempts to restore the previous folder. A crash or locked file can leave `busy`, `pending`, an empty history or a partially completed move. Stop on errors. Preserve the target and history together, check for active writers, and compare `pending/before`, `pending/stage` and the target against the last committed record and reviewed checkout. Restore a known consistent pair from a trusted backup before retrying. Never discard unknown files to make a check pass.

Run `pwsh -NoProfile -File ./tools/test-project-manager.ps1` for disposable filesystem checks. These checks do not establish host discovery or activation.
