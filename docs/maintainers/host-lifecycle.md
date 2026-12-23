# Local host lifecycle checks

Earlier trials of both CLIs kept listing a skill when its selection guide was stale or missing. Repeat discovery with the current IDs before relying on a host. Check the selected path and compare the complete folder against the reviewed release. Preserve local edits and keep the previous copy outside discovery roots so you can restore it and repeat the checks.

## Reproduce

Run from the repository root in PowerShell 7 on Windows. Verify that `copilot` resolves to a trusted application and that the running OpenCode CLI belongs to your intended local service.

```powershell
$cli = (Get-Process opencode-cli | Select-Object -First 1).Path
if (!$cli) { throw 'No running OpenCode CLI found' }
pwsh -NoProfile -File tools/test-host-discovery.ps1 -Client OpenCode -Executable $cli -RunLocal
pwsh -NoProfile -File tools/test-host-discovery.ps1 -Client Copilot -Executable copilot -RunLocal
```

Without `-RunLocal`, discovery exits 2 before executable lookup. Each opted-in run uses a new temporary tree. Copilot queries its catalog directly with a temporary profile, `COPILOT_OFFLINE=true`, disabled updates and telemetry, and a process-only plugin mount.

OpenCode uses the existing service and its normal inherited discovery policy. Only the OpenCode branch closes its temporary locations between changes, checks for a unique marker and waits for three consistent catalog snapshots on empty controls. Initial indexing exceeded the old 12-second limit; the retry loop now allows 60 seconds per catalog, excluding any overrun by an individual CLI call.

## 0.89 preview recheck · 2026-12-22 UTC

On Windows x64, OpenCode 2.6.6 and Copilot CLI 1.0.114-0 discovered the three project skills, recognized a changed entry, restored the original copy and stopped listing it after managed removal. OpenCode also returned the entry bodies and supporting guides. Copilot listed the temporary plugin and removed it after unmounting. Both hosts still listed a copy with a missing reference, which the local file check rejected.

Use `./lait agents verify` with the project and host for managed installations. For manual copies, follow the [folder verification steps](../install.md#project-local-folders). No model prompt was submitted; discovery alone leaves activation and advice quality unverified.

## 0.27 recheck · 2026-12-22 UTC

OpenCode 2.6.6 and Copilot CLI 1.0.114-0 passed the disposable project tests with the 0.27 entries. Copilot also mounted and removed the temporary plugin. A stale or missing guide did not prevent the entry from appearing in either host. Check payload integrity separately. No prompt was submitted.

## 0.20 recheck · 2026-12-22 UTC

The 0.20 entries passed the same temporary lifecycle checks on both clients. The first OpenCode trial was interrupted by a server restart. Its marked scratch copy was removed and a fresh trial passed. Both hosts still listed an incomplete skill. Independently, a generated WinUI project passed managed OpenCode installation, byte verification and removal. No prompt activation or recommendation quality follows from these results.

## 0.14 recheck · 2026-12-22 UTC

OpenCode 2.6.6 and Copilot CLI 1.0.114-0 repeated the temporary project lifecycle with the new manifests. Copilot also passed temporary plugin mount and removal. Both still listed entries missing a guide. No prompt was submitted. The `./lait` checkout command is separate from host registration.

## 0.13 development recheck · 2026-12-22 UTC

The revised skills passed the same project lifecycle on OpenCode 2.6.6 and Copilot CLI 1.0.114-0. Both hosts still listed a folder with a missing guide. Both checks also passed with the integrated 0.13 manifests; no activation prompt was sent.

## 0.9 recheck · 2026-12-22 UTC

Both clients below passed the temporary project lifecycle again with the updated entries. The OpenCode CLI required an explicit `-Executable` path on this machine. Copilot also passed temporary plugin mounting and removal. Both still listed copies with missing references. No prompts were submitted; activation remains unverified for this revision.

## Observed on 2026-12-21

PowerShell 7.6.11. Both commands passed with the 0.6, 0.7 and 0.8 local candidates. On Windows the script applies [the manager](../project-manager.md) to disposable projects only, runs Doctor before and after the separate file replacement trials, then uninstalls. The earlier 0.4 and 0.5 checks used direct copies. A failed OpenCode location disposal raises an error after attempting both disposals and restoring the environment. Use [installed-folder verification](../install.md#project-local-folders) to check the entry and every supporting file independently of the host listing.

| Check | OpenCode 2.6.6 | Copilot CLI 1.0.114-0 |
| --- | --- | --- |
| Empty control, then three project skills | Expected IDs, paths, descriptions, entry bodies and all nine guides via the file API on initial discovery | Expected names, enabled state, project paths and descriptions |
| Temporary plugin mount in the empty project | Outside this check | Enabled external plugin at the manifest version, three enabled plugin skills, zero matching skills after unmount |
| Replace the main skill in place with a marked description, body and selection guide | Revised description, body and guide matched | Revised description matched at the same path |
| Restore only the old `references/selection.md`, then withhold it | Revised entry remained listed in both cases; file API returned the old content in the stale case | Revised entry remained listed in both cases |
| Restore the saved original folder | Original entry and guide rediscovered | Original description and project path rediscovered |
| Add a second copy of the main skill with changed metadata under `.agents/skills/` | Only the copy under `.opencode/skills/` listed for that ID | Only the copy under `.github/skills/` listed for that name |
| Remove second copy, then uninstall project skills | Three original sources, then zero matching IDs | Three original sources, then zero matching names |

The local file list accepted the stale guide, but its SHA-256 differed from the revised copy. The same list rejected the missing guide. Rollback compared every restored main-skill file against the repository by SHA-256. The missing-file case skipped the affected OpenCode file read. Copilot catalog checks did not exercise body or guide reads.

These observations cover a synthetic project update and a specific pair of directories. They establish neither general precedence nor whether each host scanned the second directory. No live reload guarantee, model invocation, routing, installed-plugin upgrade, remote configuration, global settings change or paid access was tested. A hard interruption can leave a temporary tree behind; verify ownership before cleanup.
