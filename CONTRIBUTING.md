# Contributing to Local AI Toolkit

Local AI Toolkit `1.0.0-beta.6` welcomes contributions. Use [Issues](https://github.com/kim-fung/local-ai-toolkit/issues/new/choose) for bugs and specific improvements, [Discussions](https://github.com/kim-fung/local-ai-toolkit/discussions) for questions and ideas, and pull requests for code or documentation. Retain the [MIT license](LICENSE) and [applicable notices](NOTICE.md).

**Suspect a vulnerability or privacy incident?** Do not open an issue or start a public discussion. Use only GitHub private vulnerability reporting as described in [SECURITY.md](SECURITY.md). If unavailable, keep the information private and wait.

## Report a bug or suggest a change

Search existing issues first. Choose **Bug report** for unexpected behavior or incorrect instructions. Include the version, a minimal fictional example and expected versus actual results. Choose **Feature suggestion** for a new capability or easier workflow. Explain the problem and how you would recognize a good result. Please discuss substantial changes before implementing them.

Treat every submission as public. Omit secrets, real prompts, personal paths, device IDs, documents, screenshots and raw logs. Use relative paths and synthetic data. A submission does not guarantee a response, implementation or merge.

## Prepare a pull request

For a first contribution, [browse good first issues](https://github.com/kim-fung/local-ai-toolkit/labels/good%20first%20issue). Comment with your proposed approach before starting so others know what you are working on. A documentation fix can be as small as clarifying one confusing step and showing its expected output.

Work on a focused branch in your fork. Check the [support matrix](docs/compatibility.md) and include a regression test for a fix where possible. Update affected examples and instructions. Preserve preview, explicit permission for side effects and a useful fallback without a model. Review agent-generated changes yourself.

| Change | Location |
|---|---|
| Agent guidance | [Skills](plugins/local-ai-toolkit/skills/) |
| Adapters and components | [Source](src/) |
| Starters and samples | [Templates](templates/) and [examples](examples/README.md) |
| Command line | [Tools](tools/) and [CLI reference](docs/cli.md) |

## Check your change

Use PowerShell 7.4+ on Windows from the root of a [trusted checkout](README.md#try-offline-search-without-a-model). Review scripts before running them. Start with the smallest relevant check:

| Changed area | Command | Scope |
|---|---|---|
| `docs/` or README | `./tools/check-docs.ps1` | Stage new documents first so the checker sees them. |
| `plugins/` | `./tools/check-skill.ps1` | Check the local skill layout and contents. |
| `src/` | `./src/test.ps1` | .NET 11 SDK and reference packs; add `-WithNode` for JavaScript with Node 22+. |
| `templates/` | `./tools/test-starter.ps1` | Generate disposable projects and check drift without launching an app. |
| CLI and `tools/` | `./tools/test-cli.ps1` | Synthetic CLI fixtures. Run the matching `test-*.ps1` for other tools. |

**Seeing `Review drift`?** The [distribution checker](docs/distribution.md) pins selected files, including skills, templates, SDK files and `SECURITY.md`. Even `test-all.ps1 -SkipExamples` checks those pins. Identify the changed group with `./tools/check-distribution.ps1 -Json`, explain the affected files in your PR and ask for maintainer review. Never replace digests just to make a test pass. Exit 2 from the checker itself is the expected release hold; exit 1 means the inputs need review.

For broader changes:

```powershell
./tools/check-source-tree.ps1
./tools/check-preview.ps1
./tools/check-skill.ps1
```

Run the source check after staging intended changes, including ignore rules. It checks indexed paths, not contents or history. Inspect `git diff --cached` yourself and review every commit before pushing. Exclude caches, build output, model weights and SDK binaries.

GitHub runs [some of these tests](docs/maintainers/github-tests.md) on every pull request. A maintainer has to approve the run for outside contributors.

Use a clean, committed checkout for the suites below. Packaging checks compare working files with committed contents.

| Command | Coverage |
|---|---|
| `./tools/test-all.ps1 -SkipExamples` | Core checks and some PowerShell examples only. Omits the Node and .NET example block, including SDK builds, generated starters and integration fixtures. |
| `./tools/test-all.ps1` | For full default coverage use Windows x64, PowerShell 7.5+, Node.js 22+ and .NET SDK 11.0.101 with .NET 11 runtime and reference packs. PowerShell 7.4 omits the image organizer test. |

For source-library tests and examples use `pwsh -NoProfile -File src/test.ps1 -WithNode` with the .NET 11 SDK and Node available locally. Extra builds are opt-in. Check the local prerequisites for [WinUI](examples/winui-local-ai/README.md) before `-BuildWinUI` and for [Knowledge Explorer](examples/knowledge-explorer/README.md) and [Receipt Review](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/receipt-review/README.md) before `-BuildDesktop`.

In the PR, link relevant issues, explain behavior and permissions, and report checks, omissions and risks. Fixture results do not establish installed app, device, model or agent behavior. Submit only work you have the right to contribute under MIT. Identify reused material, its source, applicable terms and required notices; do not assume third-party material is MIT-licensed.
