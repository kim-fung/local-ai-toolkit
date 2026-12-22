# <img src="site/mark.svg" width="38" height="38" alt=""> Windows Local AI

Add offline search to a Windows app without changing frameworks. Try keyword search first, then compare it with a local model that searches by meaning. This source toolkit includes a PowerShell CLI, reusable adapters, app starters and optional coding agent skills.

**0.69.0-preview.1** · [MIT](LICENSE) · [Developer guide](docs/product-map.md) · [CLI reference](docs/cli.md) · [Examples](examples/README.md) · [Troubleshooting](docs/troubleshooting.md)

## Try offline search without a model

**Windows + PowerShell 7.4+ + a trusted checkout.** Once you have the source, the demo runs offline without a separate SDK, model, provider, coding agent or app project.

Already have a reviewed copy? Open PowerShell at its root. Otherwise, ask the person who supplied this preview for the approved source and revision. If you have repository access and permission to connect, you can obtain a copy with Git:

```powershell
git clone https://github.com/kim-fung/windows-local-ai.git
cd windows-local-ai
git rev-parse HEAD
```

Compare the revision with the one you trust and review [winai.ps1](winai.ps1) before running it. Cloning requires network access; skip it for an existing offline checkout.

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

**Both lines mean the demo worked.** No notice contains both words in “swimming pool”. This tests keyword lookup, not model inference.

**Next, preview a .NET search app.** This shows the starter plan without creating files or building the app:

```powershell
./winai new search --framework dotnet
```

Follow the [starter walkthrough](docs/starters.md) to choose a destination, approve creation and validate the project. In the generated folder, `./run.ps1 -Query 'blue box'` should find the returns notice. See the **[developer map](docs/product-map.md)** for other paths.

Prefer WinUI? Check the [WinUI prerequisites](templates/winui/README.md) first: building requires .NET SDK **11.0.101** and [eight local package archives](templates/winui/feed.csv) staged separately.

If the demo fails, check for missing source with `./winai readiness --demo`. For automation, add `--json` to the demo command. Only a successful run reports `"verified":true`. See the [CLI reference](docs/cli.md) for exit codes.

## Choose a starting point

| Use | Start here |
|---|---|
| Coding agent | [Try the skill in your project](#try-it-in-a-project) to plan a feature before editing. |
| CLI | [Preview changes to an existing app](#extend-an-existing-app) or [start a WinUI 3, .NET or Electron project](docs/starters.md). |
| Reusable source libraries | [Search authorized passages](docs/components.md) or [review a caption](docs/components.md#review-a-caption-without-saving-it) in .NET or JavaScript. |
| WinUI 3 app | [Build Local AI Explorer](#explore-the-apps) to inspect search results and their sources. |

**What needs more than the checkout?** [MiniLM search](examples/node-semantic/README.md) needs separate model and runtime files. [Local chat](examples/local-chat/README.md) needs a separately running provider for real responses. The [performance dashboard](examples/performance-dashboard/index.html) shows recorded results, not a benchmark of your PC. See [compatibility](docs/compatibility.md) for what was tested.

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

**Choose one route per skill.** For a [manual copy](docs/install.md#project-local-folders), skip the commands below. For a managed copy, start with an existing sample project **without** that skill. From the toolkit root, replace the path and preview:

```powershell
$project = 'C:\work\Reader'
./winai agents install --host-name OpenCode --project $project
```

Review the destination and backup paths. Only if approved, install and verify the files:

```powershell
./winai agents install --host-name OpenCode --project $project --apply
./winai agents verify --host-name OpenCode --project $project
```

File verification does not prove activation. Confirm the active path in your host and start a fresh conversation:

> Use windows-local-ai. Help users find articles by meaning on a flight. Keep the existing app working without a model. Give me an approach, an alternative and a test before editing or downloading anything.

For other hosts, use the [folder matrix](docs/host-routes.md). `VSCode` and `VisualStudio` map to `Copilot`; install only once. [Verification](plugins/windows-local-ai/skills/windows-local-ai-verify/SKILL.md) and [migration](plugins/windows-local-ai/skills/windows-local-ai-migrate/SKILL.md) are optional skills. [Update, roll back or uninstall](docs/install.md#verify-update-or-remove).

## Extend an existing app

Keep the app **outside this toolkit**. For example, use `C:\work\Reader` alongside `C:\work\windows-local-ai`, never inside it. The CLI refuses in-place edits under its own checkout.

```powershell
./winai plan search --project 'C:\work\Reader'
./winai add search --project 'C:\work\Reader' --integrate --plan
```

The first command prints generic advice. The second reads one project manifest and root filenames and shows a proposed adapter, its source hash and an approval ID. Neither writes files. The [integration walkthrough](docs/integration.md) explains how to apply, connect the caller, test and undo. Without `--integrate`, `add` previews a separate companion project.

For new apps, preview `./winai new knowledge --framework winui`, `./winai new chat --framework dotnet` or `./winai new search --framework electron`. Check [prerequisites](docs/starters.md) first: the WinUI build needs a local package feed that isn't bundled.

## Explore the apps

![Local AI Explorer Home with Explore the log, Playground, Chat and Vision before the first run](site/explorer.png)

[Build Local AI Explorer](examples/local-ai-explorer/README.md) with the required local package feed, then open it with `./winai examples run explorer --run-local`. Choose **Home → Explore the log → Find keywords** to find the ferry time without a model. Use **Developer** to preview starter code. Model actions require separate choices. See [tutorials](docs/tutorials.md) and [performance dashboard](examples/performance-dashboard/index.html) for limitations.

## Get help

Run `./winai help` or open [site/index.html](site/index.html) locally for the offline guide. If a step fails, check the [troubleshooting guide](docs/troubleshooting.md) with a synthetic example. This preview [does not accept submissions](CONTRIBUTING.md). See [Security](SECURITY.md) before sharing any details.

## License

Original project material is available under the [MIT License](LICENSE). Keep the copyright and permission notice with copies or substantial portions. Separately acquired models, runtimes, datasets and other third-party materials have their own terms. See [NOTICE.md](NOTICE.md). NOTICE.md is not a complete third-party attribution inventory; check the terms of anything you obtain or redistribute. Review agent suggestions, generated code and model output before relying on them.

[Changes](CHANGELOG.md) · [Scope and limitations](ROADMAP.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
