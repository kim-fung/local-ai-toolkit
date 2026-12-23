# Manage one project skill

Run PowerShell 7 on Windows from a trusted checkout. Review the manager, `tools/collection.ps1`, `tools/integration.ps1` (plan hashing) and the selected `plugins/local-ai-toolkit/skills/<id>` files first. The checkout supplies the bytes, including any local edits. The manager never downloads a release, runs a skill, starts a host or changes host settings.

Choose an existing, trusted project on a local fixed drive. Use a full drive path or a relative path without `..`. Avoid global directories, profile and configuration roots, short names, linked paths and shared or concurrently edited projects. Stop writers during the operation. Review the resolved target, source, inventory and planned moves before adding `-Apply`.

The manager normalizes paths before writing. It refuses profile and application-data roots themselves while allowing ordinary project and temporary folders beneath them. It protects the entire home `.config` tree (including `.config/opencode`) and the trees selected by `XDG_CONFIG_HOME`, `OPENCODE_CONFIG_DIR`, `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `COPILOT_HOME`. A trailing separator or different case does not change the boundary.

```powershell
pwsh -NoProfile -File ./tools/manage-project.ps1 -Action Install -Project 'C:\work\example' -HostName OpenCode
```

Pause here. Check `Install files` against the reviewed skill, confirm the destination and backup location belong to this project, and keep the history out of source control. After approving the plan, replace `ID` below with the exact 64 uppercase hexadecimal characters after `Plan ID:`.

```powershell
pwsh -NoProfile -File ./tools/manage-project.ps1 -Action Install -Project 'C:\work\example' -HostName OpenCode -Apply -ExpectedPlan ID
pwsh -NoProfile -File ./tools/manage-project.ps1 -Action Doctor -Project 'C:\work\example' -HostName OpenCode
```

`-ExpectedPlan` is optional for `Install`, `Update`, `Rollback` and `Uninstall` with `-Apply`. It checks the action, resolved host destination, exact skill, installed inventory, verified history for that skill and host, checkout bytes and resulting inventory (including restored files). It is not a signature or a lock. Existing `-Apply` commands still work without checking a prior preview. No history migration is needed.

**Stale or incorrect plan:** The manager refused the change before writing. Repeat the same command without `-Apply` and `-ExpectedPlan ID`. Review what changed before using the new ID. If files were edited or history is damaged, preserve them and follow the recovery guidance below instead of dropping the check.

`-Skill` selects one exact ID: `local-ai-toolkit` (default), `local-ai-toolkit-verify` or `local-ai-toolkit-migrate`. The target is `<project>/<root>/skills/<id>`: OpenCode uses `.opencode`, Copilot `.github`, Claude `.claude` and Codex `.agents`. A folder for the same ID in another of these four roots blocks the operation. Check renamed copies, ancestor folders, global skills, plugins and custom discovery paths separately. After each change, follow the [host checks](install.md) to confirm which copy the client actually loads.

| Action | Behavior |
| --- | --- |
| `Install` | Create a missing copy. An identical managed install needs no changes. Existing unmanaged folders require manual review, even with matching bytes. |
| `Doctor` | Always read-only. Require a managed copy matching both recorded state and the checkout. Missing files, drift and conflicts raise errors. |
| `Update` | After reviewing a new checkout, replace an intact managed copy with that checkout's files. Review the direction yourself; there is no version ordering. |
| `Rollback` | Undo the last applied change for this host and ID, including an install or uninstall. A second rollback reverses the first. Doctor can report a checkout difference after restoration. |
| `Uninstall` | Move the intact managed folder into history. Keep sibling files, parent directories and backups. |

All changes default to a dry run. Each invocation checks the exact allowlisted tree and a SHA-256 inventory of relative names and file contents. Unknown files, extra directories, links, edited copies and inconsistent history block changes.

**Upgrading an older managed copy:** The sole supported layout transition adds `LICENSE` and `NOTICE.md`. Both must have been absent and all earlier files must match the recorded inventory. Preview `update`, check the listed changes and only then repeat with `--apply`. A rollback to a pre-notice backup keeps the original backup intact and includes the current legal texts with the restored sources. If the sources are unchanged, that rollback is a no-op. Removing both files from a current installation cannot turn it into a valid legacy copy. For any other layout change use the original checkout to retire the previous installation separately.

## Verify a rollback

1. Preview `-Action Rollback` with the same project, host and skill. Check `Rollback destination fingerprint` against the SHA-256 inventory you intend to restore. `Checkout` identifies the comparison source; rollback copies from the latest record's `before/`. A destination of `absent` removes the copy.
2. After review, repeat with `-Apply -ExpectedPlan ID` using the rollback **Plan ID**, not the destination fingerprint. Compare `PASS: verified <target> = <fingerprint>` with the preview. The manager checked the final target and recorded the change. **A second rollback reverses the restoration**, returning to the fingerprint shown in the preview. It does not step further back through history.
3. For a restored copy, run `-Action Doctor` from the trusted checkout matching that fingerprint. If you run it from a different revision, `Installation intact: matches verified history` followed by checkout drift means the restoration agrees with local history. Doctor still exits nonzero when the bytes differ. For `absent`, expect `Removal verified` and a nonzero `not installed` result from Doctor.

## Read the diagnostics

- **`Managed copy differs from checkout: references/proof.md`** identifies a difference without establishing which copy is newer. Review that resource in the checkout. To adopt it, preview `-Action Update` with the same project, host and skill. `Update files` lists the differences. Apply only after review, then run `Doctor` again.
- **`Edited installation`** means the recorded inventory failed. Preserve the target and history before recovery. The listed differences compare the target with today's checkout. History records one aggregate hash, so even zero differences from today's checkout cannot prove the recorded copy is intact.
- **`Installation: Missing: references/proof.md`** identifies the missing relative resource. For `Checkout`, verify the trusted source first. For `Installation` or a numbered `Backup`, follow recovery below. Avoid patching individual files from a different revision.

Plans list relative names for files whose bytes change or which appear or disappear. The manager still replaces or moves the whole skill folder. Diagnostics omit file contents; review local paths and inventory hashes before sharing output.

## History and recovery

Keep `<project>/.local-ai-toolkit/<root>/<id>/` private and outside host discovery and source control. The tool leaves ignore rules alone. Each numbered directory records the resulting inventory or `absent`; `before/` holds the previous folder when one existed. History grows with each change. Review the project and history before trusting them: hashes detect drift but cannot authenticate a project that supplies its own history. File permissions, timestamps and alternate streams are outside the inventory.

Apply stages and checks new files, moves the old folder aside, then verifies the final target. Renaming `pending` to a numbered directory commits the change. A caught error attempts to move any published replacement back to `pending/stage` and restore the original from `pending/before`. A crash or locked file can interrupt recovery. The manager refuses further operations while unfinished state remains.

Stop all writers and preserve a separate copy of the target and history together. Inspect `busy`, `pending`, the target and all numbered records before moving anything. Keep recovery evidence outside discovery and manager history.

- **Previous records exist:** The latest trusted, consecutive committed record determines what belongs at the target, even if the checkout has changed. Its `before/` belongs to the preceding state. If the target needs restoration, verify `pending/before` or a trusted backup against the latest committed inventory first. For `absent`, preserve any remaining target outside discovery. Keep every committed record in place. Once the target agrees, archive the interrupted `pending` and stale `busy` entries separately. Preview the intended action again.
- **Interrupted first install:** Confirm independently that no prior installation or committed history existed. The expected state is an absent target. Archive any partially published target and the entire uncommitted history folder for this host and ID, even if empty. Leave sibling skills and their histories intact. Preview `Install`, review the source, apply and run `Doctor`.

If records are missing, inconsistent or untrusted, stop and restore a known consistent target and history from a trusted backup. Never promote staged files to a committed record or discard unknown files to make a check pass.

Run `pwsh -NoProfile -File ./tools/test-project-manager.ps1` for disposable filesystem checks. The [separate host checks](maintainers/host-lifecycle.md) exercise managed installation, Doctor and removal with OpenCode and Copilot CLI. They do not establish automatic activation or compatibility with every client.
