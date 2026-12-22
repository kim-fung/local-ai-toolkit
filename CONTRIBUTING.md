# Contributing

Windows Local AI is a preview (`1.0.0-beta.1`). Please wait for maintainers to announce the opening of submissions before filing issues or sending pull requests, even if GitHub shows a submission button. For security or privacy concerns, follow [SECURITY.md](SECURITY.md) and keep the details private. The notes below help you change your own copy. The [MIT License](LICENSE) allows that; keep the copyright and permission notice. See [NOTICE.md](NOTICE.md) for third-party terms.

## Where to make a change

| Change | Location |
|---|---|
| Coding agent guidance | [plugins/windows-local-ai/skills/](plugins/windows-local-ai/skills/) |
| Reusable adapters and components | [src/](src/) |
| New project starters | [templates/](templates/) |
| Sample applications | [examples/](examples/README.md) |
| Command line behavior | [tools/](tools/) and the [CLI reference](docs/cli.md) |

## Check your change

Use PowerShell 7.4 or later on Windows, from the root of a [trusted Git checkout](README.md#try-offline-search-without-a-model). Review scripts before running them. For documentation changes, start with `./tools/check-docs.ps1` to check tracked Markdown links and anchors locally. For broader checks:

```powershell
./tools/check-source-tree.ps1
./tools/check-preview.ps1
./tools/check-skill.ps1
```

Run the source check after staging changes, including any intended `.gitignore` edits. It checks indexed paths against repository ignore rules and common model, cache and build filenames. It stops if a local ignore file affecting the check is unstaged. It does not examine file contents, scan history or certify that a change is safe to share. Review `git diff --cached` yourself. If a local file was staged accidentally, use `git restore --staged -- PATH` to keep the file on disk and remove the staged change.

Use a clean, committed checkout for either suite below. Packaging checks compare committed contents with working files. Choose the run that matches your setup and record any omissions:

| Command | Coverage and prerequisites |
|---|---|
| `./tools/test-all.ps1 -SkipExamples` | Runs core checks and some PowerShell examples. Skips the Node and .NET example block, including SDK builds, generated starters and integration fixtures. It is not the full suite. |
| `./tools/test-all.ps1` | For full default coverage on Windows x64, use the pinned **.NET SDK 11.0.101** with .NET 11 runtime and reference packs, **Node.js 22+** and **PowerShell 7.5+**. PowerShell 7.4 omits the image organizer test. |

Extra builds are opt-in. `-BuildWinUI` needs the [eight archives in the local feed](examples/winui-local-ai/README.md). For `-BuildDesktop`, check [Knowledge Explorer](examples/knowledge-explorer/README.md) and [Receipt Review](examples/receipt-review/README.md) for desktop and cached package requirements. These dependencies are not bundled. Read each example's prerequisites before building.

The [preview checks](docs/preview-checks.md) validate versions, license copies and static guide links. To run the source-library examples and tests together, use `pwsh -NoProfile -File src/test.ps1 -WithNode` with the .NET 11 SDK and Node available locally.

Passing checks do not show that a model, device, packaged app or coding agent behaves correctly. Test those on your target.

## Good practice

- Use synthetic data. Never commit credentials, personal files, model weights or SDK binaries.
- Record the source, license and required attribution for any reused code or assets.
- Keep a working fallback when a model is unavailable.
- Review agent-generated changes yourself before using them.
