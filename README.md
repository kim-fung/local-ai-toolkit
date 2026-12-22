# <img src="site/mark.svg" width="38" height="38" alt=""> Windows Local AI

Add offline search to your Windows app without changing frameworks. Start with keywords, then try a local model for search by meaning. The examples also cover chat, OCR, image descriptions and transcription.

**0.59.0-preview.1 · Preview · [MIT](LICENSE)** · [Offline guide](site/index.html) · [CLI reference](docs/cli.md) · [Examples](examples/README.md) · [Compatibility](docs/compatibility.md)

## Try offline search without a model

Open **PowerShell 7.4+ on Windows** at the root of a trusted checkout. You don't need a separate SDK, network connection or app project.

**Preview** the test without compiling or running the adapter:

```powershell
./winai demo
```

**Run** only after reviewing the [C# adapter](src/SearchAdapter/LocalSearch.cs). This compiles it in memory and searches three fictional notices:

```powershell
./winai demo --run-local
```

**Expected first two lines:**

```text
garage charging: Charging is available in the garage. [notice 2]
swimming pool: No matching notice.
```

The second result is intentional: no notice contains both keywords. This tests keyword lookup, not model inference.

Check for missing source with `./winai readiness --demo`. For automation, add `--json` to the demo command. Only a successful run reports `"verified":true`. See the [CLI reference](docs/cli.md) for exit codes.

## Choose a starting point

| Use | Start here |
|---|---|
| Coding agent | [Try the skill in your project](#try-it-in-a-project) to plan a feature before editing. |
| CLI | [Preview changes to an existing app](#extend-an-existing-app) or [start a WinUI 3, .NET or Electron project](docs/starters.md). |
| Reusable source libraries | [Search authorized passages](docs/components.md) or [review a caption](docs/components.md#review-a-caption-without-saving-it) in .NET or JavaScript. |
| WinUI 3 app | [Build Local AI Explorer](#explore-the-apps) to inspect search results and their sources. |

For semantic search, see [MiniLM search](examples/node-semantic/README.md) and its separate asset requirements. A relevant passage can still miss the answer; check the evidence before displaying a claim.

## Choose a runtime and verify a model pack

Compare [local providers](docs/providers.md), [estimate storage and memory needs](examples/deployment-preflight/README.md) or [distinguish device inventory from execution evidence](docs/platform-32.md).

```powershell
./winai runtime list
./winai models list --json
# Only after approving local reads, replace the example paths with your own:
./winai models status --directory 'C:\work\models' --json
./winai models verify --model minilm --path 'C:\work\models\minilm.onnx' --json
```

The first two commands read the catalog and expected file list. They do not detect installations. `models status` checks five named files for three packs in an existing folder outside the checkout. `models verify` checks one graph. Neither downloads anything. If the vocabulary is missing, search and compact both have gaps; vision can still pass. Even when every file matches, test the runtime separately on your target. See the [catalog](docs/catalog.md) and [offline gallery](site/index.html).

## Try it in a project

Local app inference does not guarantee local agent processing. Review your coding agent's data policies and provider settings. Use synthetic examples and avoid private files in trials.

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

[Build Local AI Explorer](examples/local-ai-explorer/README.md) with the required local package feed, then open it with `./winai examples run explorer --run-local`. Choose **Home → Explore the log → Find keywords** to find the ferry time without a model. Use **Developer** to preview starter code. Model actions require separate choices. See [tutorials](docs/tutorials.md) and [performance dashboard](examples/performance-dashboard/index.html) for limitations.

## License

Original project material is available under the [MIT License](LICENSE). Keep the copyright and permission notice with copies or substantial portions. Separately acquired models, runtimes, datasets and other third-party materials have their own terms. See [NOTICE.md](NOTICE.md). NOTICE.md is not a complete third-party attribution inventory; check the terms of anything you obtain or redistribute. Review agent suggestions, generated code and model output before relying on them.

[Changes](CHANGELOG.md) · [Scope and limitations](ROADMAP.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
