# Windows Local AI

Build offline search, chat, OCR, image descriptions and transcription into Windows apps with your coding agent. Keep your existing framework and runtime, or compare Windows ML, Foundry Local, Windows AI APIs, ONNX Runtime and other [local providers](docs/providers.md).

**0.49.0-preview.1 · Preview · [MIT](LICENSE)** · [Offline guide](site/index.html) · [CLI reference](docs/cli.md) · [Examples](examples/README.md) · [Compatibility](docs/compatibility.md)

## Choose a starting point

| I want to… | Start here |
|---|---|
| Get help from a coding agent | [Try one skill](#try-it-in-a-project). No model required. |
| Add a feature to an existing app | [Preview an integration](#extend-an-existing-app) before changing files. |
| Start a new project | [Generate a WinUI 3, .NET or Electron starter](docs/starters.md). |
| See what runs on this PC | [Explore the native workbench](#explore-the-apps) with optional cached models. |
| Check whether a model fits offline | [Compare storage, workspace and peak memory](examples/deployment-preflight/README.md). |
| Check an existing model file | [Verify a pinned local graph](docs/cli.md) without loading it. |
| Diagnose a hardware claim | [Distinguish device inventory from execution evidence](docs/platform-32.md). |

For a first result in **PowerShell 7.4+ on Windows**, run this in the trusted checkout:

```powershell
./winai setup
./winai readiness --demo
./winai demo
# After reviewing the source and approving execution:
./winai demo --run-local
```

`setup` prints the steps, `readiness --demo` checks for the source, and `demo` previews the test. The last command runs the C# keyword adapter on three fictional notices. Expect a garage charging notice with a citation, then no match for a swimming pool. It needs no model, network or project access. Add `--json` to the readiness or demo commands for automation. Only the executed demo can report `verified: true`. Run `./winai` for the guided menu.

**Next:** `./winai new search --framework electron` previews an Electron app without writing files. For a real local encoder, see [MiniLM search](examples/node-semantic/README.md) and its separate asset requirements. A relevant passage can still miss the answer; check the evidence before displaying a claim.

## Verify a model you already have

```powershell
./winai models list --json
# Replace the example path with a reviewed local copy, outside this checkout.
./winai models verify --model minilm --path 'C:\work\models\minilm.onnx' --json
```

Listing shows expected files. Verification reads the selected file and compares its length and SHA-256. A matching graph still needs its companion files, a compatible runtime and a successful test on your target. No model is downloaded. See the [catalog](docs/catalog.md) and [offline gallery](site/index.html).

## Try it in a project

Copy the entire [windows-local-ai folder](plugins/windows-local-ai/skills/windows-local-ai) into your host's project skill directory, including its scripts and references. For a managed copy, replace the path below and choose `OpenCode`, `Copilot`, `Claude` or `Codex`:

```powershell
./winai agents install --host-name OpenCode --project 'C:\work\Reader'
```

Review the preview. Repeat with `--apply` only to install. Replace `install` with `verify` and omit `--apply` to check the files. Confirm the active path in your host and start a fresh conversation:

> Use windows-local-ai. Help users find articles by meaning on a flight. Keep the existing app working without a model. Give me an approach, an alternative and a test before editing or downloading anything.

For other hosts, use the [folder matrix](docs/host-routes.md). [Verification](plugins/windows-local-ai/skills/windows-local-ai-verify/SKILL.md) and [migration](plugins/windows-local-ai/skills/windows-local-ai-migrate/SKILL.md) are optional. Use one installation route per skill. [Verify, update or remove a copy](docs/install.md#verify-update-or-remove).

## Extend an existing app

Keep the app **outside this toolkit**. For example, use `C:\work\Reader` alongside `C:\work\windows-local-ai`, never inside it. The CLI refuses in-place edits under its own checkout.

```powershell
./winai plan search --project 'C:\work\Reader'
./winai add search --project 'C:\work\Reader' --integrate --plan
```

The first command prints generic advice. The second reads one project manifest and root filenames and shows a proposed adapter, its source hash and an approval ID. Neither writes files. The [integration walkthrough](docs/integration.md) explains how to apply, connect the caller, test and undo. Without `--integrate`, `add` previews a separate companion project.

For new apps, preview `./winai new knowledge --framework winui`, `./winai new chat --framework dotnet` or `./winai new search --framework electron`. Check [prerequisites](docs/starters.md) first: the WinUI build needs a local package feed that isn't bundled.

## Explore the apps

![Local AI Explorer showing an offline field-log example](site/explorer.png)

After [building Local AI Explorer](examples/local-ai-explorer/README.md), open it with `./winai examples run explorer --run-local`. Compare results, inspect sources and use **Developer** to preview starter code. Model actions require separate choices. See [tutorials](docs/tutorials.md) and [performance dashboard](examples/performance-dashboard/index.html) for limitations.

The coding agent has its own data policies. Local app inference does not guarantee local agent processing. Use synthetic examples, review provider settings and avoid private files in trials.

## License

Original project material is available under the [MIT License](LICENSE). Keep the copyright and permission notice with copies or substantial portions. Separately acquired models, runtimes, datasets and other third-party materials have their own terms. See [NOTICE.md](NOTICE.md). NOTICE.md is not a complete third-party attribution inventory; check the terms of anything you obtain or redistribute. Review agent suggestions, generated code and model output before relying on them.

[Changes](CHANGELOG.md) · [Scope and limitations](ROADMAP.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
