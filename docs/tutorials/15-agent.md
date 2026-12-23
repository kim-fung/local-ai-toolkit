# 15. Onboard a coding agent to one project

Give a coding assistant project guidance without granting it permission to inspect the machine or run a model. Use an approved disposable local project and one host. This example uses Copilot.

**Checked — static guidance only, no host or project inspection:**

```powershell
./lait agents list
./lait agents check --host-name Copilot
./lait init -Goal search -HostName Copilot
```

1. Review the [skill](../../plugins/local-ai-toolkit/skills/local-ai-toolkit/SKILL.md) and [project manager safeguards](../project-manager.md). With project-read approval, replace the sample path in `./lait agents install --project 'C:\work\sample' --host-name Copilot`. Preview only. Check the proposed project folder, backups and local edits. Stop if another copy would shadow it.
2. **Optional exercise:** only with installation approval, repeat that exact preview with `--apply`. Check the managed copy with `./lait agents verify --project 'C:\work\sample' --host-name Copilot` using the same real path. This checks files, not host activation.
3. With separate host and data-transfer approval, open a fresh session in the synthetic project. Verify the selected skill path and its guides, not just a catalog name. Ask: “Plan offline search over six fictional notices. No tools, inspection, downloads or edits. Give a baseline, a failure case and an approval point.”
4. Expect a keyword baseline, a no-match test and a pause before local execution. Record discovery and behavior separately. If either fails, preview `./lait rollback -Project 'C:\work\sample' -HostName Copilot` with the actual path. Review before approving any rollback; a first installation may be removed.

**Example evidence:** [host lifecycle checks](../maintainers/host-lifecycle.md) found that discovery could survive missing guidance. If host use isn't approved, review the prompt against the skill manually and leave activation unverified. A skill installation doesn't install `./lait`.
