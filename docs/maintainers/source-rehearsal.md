# Rehearse a beta source ZIP locally

**Publication is blocked. Do not upload or share this ZIP.** This is a private test of the entire committed source tree, not a release, a rights review or a sixth package. Keep it out of `dist` and any synchronized folder. The [distribution holds](../distribution.md) and [notice review](../dependency-notices.md) still apply.

Use Windows, PowerShell 7.4+, a recent Git with `archive --mtime` and `--no-lazy-fetch`, and a private local temporary directory. Start from a complete, trusted, clean checkout. Review HEAD, the scripts, Git settings and filters first. Do not run these tools on someone else's ZIP or unreviewed code.

From the repository root, to keep one ZIP **without running the demo**:

```powershell
./tools/rehearse-source.ps1 -LocalOnly -Name beta
```

The result reports the path (`lait-source-beta.zip` in the system temporary directory), file count and SHA-256. Choose a different simple name for another run. Existing files are never replaced. Remove your ZIP after inspection. The hash compares local builds; it does not authenticate the source.

To test from scratch instead, explicitly approve both temporary archives and the **local synthetic C# demo**:

```powershell
pwsh -NoProfile -File tools/test-source-rehearsal.ps1 -LocalOnly -RunLocal
```

Add `-ExpectedVersion` followed by the full planned preview version to check an independent target. The test compares two builds, extracts a fresh copy, checks preview consistency and CLI version, then checks the dry run, garage hit (notice 2) and swimming pool miss. It expects the distribution checker to exit **2** with source publication blocked; review drift or a changed hold fails the test. It checks consent, name and overwrite rejection, and tests untracked, edited and staged files in a disposable local clone. It cleans up its own outputs. No upload, install, model download or service is required.

From the extraction without `.git`, the test also previews and creates .NET, Electron and WinUI search starters in separate temporary folders. It verifies both legal files, validates each project, then checks that validation rejects an edited README and preserves the edit. This tests generation and validation only. Use the [starter walkthrough](../starters.md) for build and execution prerequisites.

The builder pins the HEAD tree, not the commit, with the same fixed timestamp as the package tools. It excludes Git history and untracked material, rejects tracked ignored or known local artifacts via the source-tree check, and refuses unignored untracked files. The extracted paths must match the index and every file must match checkout bytes, including Git's declared lockfile line endings. Legal copies must agree. Use the same Git version and settings for repeatability. If checks fail, inspect the checkout and attributes; do not disable checks or stage private files. This is not a secret scanner, target qualification, human acceptance or permission to publish.
