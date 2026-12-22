# Contributing

Windows Local AI is a preview (`0.49.0-preview.1`). It is not currently accepting issues, pull requests or other submissions. The notes below help you change your own copy. The [MIT License](LICENSE) allows that; keep the copyright and permission notice. See [NOTICE.md](NOTICE.md) for third-party terms.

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
./tools/check-skill.ps1
./tools/test-all.ps1
```

Commit your work before the full run, because the packaging checks compare committed contents with working files. If you lack the required .NET SDK or Node.js, run `./tools/test-all.ps1 -SkipExamples` and note what was skipped. Some examples have their own `test.ps1`; read the example's README first for prerequisites.

Passing checks do not show that a model, device, packaged app or coding agent behaves correctly. Test those on your target.

## Good practice

- Use synthetic data. Never commit credentials, personal files, model weights or SDK binaries.
- Record the source, license and required attribution for any reused code or assets.
- Keep a working fallback when a model is unavailable.
- Review agent-generated changes yourself before using them.
