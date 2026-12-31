# Check a preview offline

From a **trusted local source tree**, run these with PowerShell 7.4 or later. Review the scripts before running them. Do not run tools from an untrusted checkout.

```powershell
pwsh -NoProfile -File tools/check-preview.ps1 -ExpectedVersion 1.0.0-beta.6
pwsh -NoProfile -File tools/test-preview.ps1
```

The first command prints the version and link count on success. A mismatch stops the check with an error. Fix the indicated source or copy and rerun. By default, the [plugin manifest](../../plugins/local-ai-toolkit/plugin.json) defines the preview. To catch a tree that agrees on the **wrong** version, pass `-ExpectedVersion` followed by the intended full preview version from your release plan.

The second command changes one item at a time in a temporary fixture and expects specific failures. It removes the fixture afterward. `-FixtureRoot` is an internal test input, not an interface for inspecting unknown repositories. Neither check launches the CLI, runs starter code, opens a browser, fetches links or executes page scripts.

## What must agree

- The README names Local AI Toolkit, gives the canonical clone URL and directory, uses the local project mark and describes the Explorer screenshot. The guide title and catalog display name must also match. Check rendered images separately.

- The `lait` CLI and starter print the same candidate in their literal `--version` branches. A `preview.N` or `beta.N` suffix is required, with a positive integer and no leading zero. The [model catalog](../../models/catalog/catalog.json) uses only the three numeric components before the suffix. The source rehearsal also checks the long form `./local-ai-toolkit`.
- Both plugin manifests and the two versioned marketplaces agree. The third marketplace has a local source and policy instead of a version. The [collection checks](../../tools/collection.ps1) also enforce the plugin file list and byte-for-byte copies of `LICENSE` and `NOTICE.md` in the plugin and each skill.
- Current preview references in the README, security and contributing notes, product map, compatibility guide, install examples and guide page agree with the first numbered changelog heading. Older changelog entries and migration history in other documents are not current targets.
- The [website](../../site/index.html) and [offline guide](../guide/index.html) use relative files with matching case, unique HTML IDs and valid links to those IDs. The check reads static `href` and `src` attributes and simple `url(...)` references in linked CSS. The empty `data:,` icon is allowed. The website may also link to this repository on GitHub, and each linked file must exist here. Links outside the tree, remote URLs, linked target files, CSS imports and fragments on other documents are rejected. Use `tools/check-docs.ps1` separately for Markdown links.

## Limits

For the separate [source ZIP rehearsal](source-rehearsal.md), start from a clean, committed checkout. It tests an extracted copy without Git history. The five skill and plugin archives have a different payload and separate verification steps.

This is a consistency check, **not deployment readiness**. It checks files on disk, not whether Git tracks them or an archive includes them. It recognizes the current source conventions, not arbitrary PowerShell control flow, HTML, SVG or CSS. It does not validate dynamic links, rendered layout, accessibility, image contents or browser behavior. It cannot establish provenance, signing, license clearance, package integrity, model quality, device compatibility or human acceptance. Keep [package verification](../install.md) and [compatibility checks](../compatibility.md) separate.
