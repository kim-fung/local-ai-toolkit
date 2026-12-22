# Check distribution readiness offline

**Publication is blocked.** A successful private test means the check caught the expected holds, not that anyone approved a release. From a trusted checkout with PowerShell 7.4 or later:

```powershell
pwsh -NoProfile -File tools/check-distribution.ps1
pwsh -NoProfile -File tools/check-distribution.ps1 -Json
pwsh -NoProfile -File tools/test-distribution.ps1
```

The first two commands report the same decision. **Exit 2** means the inventory matches but human review and explicit release approval are pending. **Exit 1** means invalid inputs or review drift: stop, inspect `problem`, and do not rely on partial inventory. There is no approval switch or success path for publication. The third command tests the report and changes copies in a temporary directory; only that test returns zero on success. `-FixtureRoot` is for trusted test copies only.

## Read a route

Read `projectHolds` and `transition` first. The checker describes the release policy offline. It cannot inspect GitHub settings, verify a reporter's access or record a person's approval. See [Security](../SECURITY.md) for the current reporting limits.

1. **While private:** reconcile the complete source and visible history, obtain human acceptance for the [support scope](compatibility.md) and obtain explicit authorization for the exact visibility change. Confirm the operator and reporting maintainer are available. A sole maintainer should postpone the transition when unavailable. Review branch protections, fork permissions and pull request access before exposure. Public visibility exposes the source immediately, even without a tag or announcement.
2. **Only after a separately authorized transition:** immediately enable [GitHub private vulnerability reporting](https://docs.github.com/en/code-security/security-advisories/working-with-repository-security-advisories/configuring-private-vulnerability-reporting-for-a-repository). Verify the private form, permissions and notification delivery with an authorized, fictional rehearsal. The reporting gap during this transition cannot be eliminated by an offline check.
3. **Before release:** require working confidential reporting and approval of the exact artifact. Stop if the feature is absent or verification fails. Keep announcements and community intake closed until separately authorized. Do not direct security reports to public issues. Returning a repository to private cannot recall public copies.

Find the delivery in `routes`. Look up each blocker in `inventory` for its action, source paths and group SHA-256. `explicit-release-approval` is a separate decision for every route. For example, `windows-local-ai` requires both standalone attribution and SDK sample review. The verification and migration skills do not contain those samples. The plugin includes all three skills; the marketplace catalog includes the plugin. These five payloads come from the [collection allowlist](../tools/collection.ps1), not an archive inspection.

The other routes describe possible deliveries, not additional packages. The offline guide includes both screenshots and the mark. Each starter uses the [template list](../templates/inputs.json), shared launcher and legal files. The source route includes all these groups plus model metadata, prompt code, output examples and selected source inputs. The marketplace catalog is **not** the model catalog. External models and runtimes are not cleared by checking their references.

The `source` group pins the [SDK input list](../src/inputs.json) and its listed files, 20 standalone adapters, nine example lock files (including both Foundry graphs), selected runtime and example records, SDK contracts and the [security policy](../SECURITY.md). The two search adapters serve both the SDK and standalone uses. The checker uses explicit paths, so review additions separately. A matching policy file does not establish a reporting channel. Follow the policy if you encounter a security concern.

## Act on a hold

The [source rehearsal](source-rehearsal.md) checks one tree without Git metadata. Changing repository visibility would additionally expose historical commits and any other visible branches, tags and repository material. Review those separately before considering a visibility change. Limiting the support matrix does not remove experimental files from the export.

Use the [offline dependency inventory](notice-inventory.md) to identify exact versions in the example locks and the [license register](package-licenses.md) for the matching publisher records. Review applicable notices for actual shipped files separately, including generated code and any redistributable runtime.

1. Compare the proposed artifact with the [open notice review](dependency-notices.md). Trace copied material, replace or remove unresolved inputs, and include applicable notices wherever recipients need them. Check the actual generated output and dependencies, not just source declarations.
2. On drift, inspect the changes before updating the affected `$expected` values in the [checker](../tools/check-distribution.ps1) and the review notes together. The digest covers ordered `path SHA256` lines joined by LF without a final newline, using UTF-8 and uppercase file hashes of checkout bytes. Check line endings. A changed starter list or launcher stops the check before template enumeration. Matching hashes only identify the inputs; they never close an action.
3. Recheck the exact export, [preview](preview-checks.md) and [packages](install.md). Keep review evidence privately. Require an explicit release decision naming the revision, artifact digest, destination and scope. Changing the standing hold requires a separate review of the policy and tests.

This is a scoped working-tree check. It does not inventory every source file, inspect Git history or the index, fetch upstream terms, execute examples, inspect image contents, verify installed notices, run private qualification or make legal determinations. New routes or dependencies require a scope review. Never use this report alone to publish.
