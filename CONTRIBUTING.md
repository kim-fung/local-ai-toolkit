# Contributing

Windows Local AI is a preview (`0.59.0-preview.1`). It is not currently accepting issues, pull requests or other submissions. The notes below help you change your own copy. The [MIT License](LICENSE) allows that; keep the copyright and permission notice. See [NOTICE.md](NOTICE.md) for third-party terms.

## Where to make a change

| Change | Location |
|---|---|
| Coding agent guidance | [plugins/windows-local-ai/skills/](plugins/windows-local-ai/skills/) |
| Reusable adapters and components | [src/](src/) |
| New project starters | [templates/](templates/) |
| Sample applications | [examples/](examples/README.md) |
| Command line behavior | [tools/](tools/) and the [CLI reference](docs/cli.md) |

## Check your change

Use PowerShell 7.4 or later on Windows, from the root of a Git checkout you trust. Review scripts before running them.

```powershell
./tools/check-source-tree.ps1
./tools/check-preview.ps1
./tools/check-skill.ps1
./tools/test-all.ps1
```

Run the source check after staging changes, including any intended `.gitignore` edits. It checks indexed paths against repository ignore rules and common model, cache and build filenames. It stops if a local ignore file affecting the check is unstaged. It does not examine file contents, scan history or certify that a change is safe to share. Review `git diff --cached` yourself. If a local file was staged accidentally, use `git restore --staged -- PATH` to keep the file on disk and remove the staged change.

Commit your work before the full run, because the packaging checks compare committed contents with working files. If you lack the required .NET SDK or Node.js, run `./tools/test-all.ps1 -SkipExamples` and note what was skipped. Some examples have their own `test.ps1`; read the example's README first for prerequisites.

The [preview checks](docs/preview-checks.md) validate versions, license copies and static guide links. To run the source-library examples and tests together, use `pwsh -NoProfile -File src/test.ps1 -WithNode` with the .NET 11 SDK and Node available locally.

Passing checks do not show that a model, device, packaged app or coding agent behaves correctly. Test those on your target.

## Good practice

- Use synthetic data. Never commit credentials, personal files, model weights or SDK binaries.
- Record the source, license and required attribution for any reused code or assets.
- Keep a working fallback when a model is unavailable.
- Review agent-generated changes yourself before using them.
