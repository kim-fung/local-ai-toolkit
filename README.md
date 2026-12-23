<p align="center">
  <img src="site/mark.svg" width="80" height="80" alt="">
</p>

<h1 align="center">Local AI Toolkit</h1>

<p align="center"><strong>Build Windows apps with local AI.</strong><br>
Start with offline search, then add a local model using PowerShell, .NET, JavaScript or a coding agent.</p>

This is an independent project. It is not affiliated with or endorsed by Microsoft. Windows is a trademark of the Microsoft group of companies.

**1.0.0-beta.1** · [Quick start](#try-offline-search-without-a-model) · [Agent skills](#try-it-in-a-project) · [CLI](docs/cli.md) · [SDK examples](docs/components.md) · [Explorer](#explore-the-apps) · [MIT](LICENSE)

Run a search on your PC, inspect the matching notice and try a query with no answer. Then add search to an existing app or compare keyword matches with a local model. You choose when to read project files, apply changes or run inference.

**Source-only beta candidate · unreleased.** The first workflow covers Windows x64, PowerShell, a .NET search starter and reviewed search integration. The [support matrix](docs/compatibility.md) distinguishes local tests from experimental integrations. No installer, hosted service or model is included. [Upgrading from a preview?](docs/upgrade.md)

## Try offline search without a model

`lait` is short for **L**ocal **AI** **T**oolkit. Run `./lait` from the toolkit root, or spell it out as `./local-ai-toolkit`. See [migration notes](docs/upgrade.md#existing-checkouts-and-skills) before switching an older project.

You need **Windows, PowerShell 7.4+ and a trusted checkout**. The demo needs no separate SDK, model download, service or coding agent.

Clone the public repository with Git while online. If you already have a trusted checkout, open PowerShell at its root. The demo itself runs offline.

```powershell
git clone https://github.com/kim-fung/local-ai-toolkit.git
cd local-ai-toolkit
git rev-parse HEAD
```

`git rev-parse HEAD` prints the revision to include in feedback. To reproduce the [first public snapshot](https://github.com/kim-fung/local-ai-toolkit/commit/082f1eebbe7af60d26879bc9cc4bd8ad643a0257) in a fresh clone, run `git switch --detach 082f1eebbe7af60d26879bc9cc4bd8ad643a0257`. Otherwise stay on `main`. Review [the launcher](lait.ps1) before running it. For a downloaded archive, compare `Get-FileHash -Algorithm SHA256 -LiteralPath .\source.zip` with an independently trusted digest before extraction.

From the repository root, preview the demo:

```powershell
./lait demo
```

After reviewing the [C# search adapter](src/SearchAdapter/LocalSearch.cs), run it in memory against three fictional notices:

```powershell
./lait demo --run-local
```

The first two lines should be:

```text
garage charging: Charging is available in the garage. [notice 2]
swimming pool: No matching notice.
```

**Both results are expected.** A match needs every query term in one notice. No notice mentions both “swimming” and “pool”. This gives you a baseline before adding a model.

**Next: [edit your first .NET app](docs/starters.md).** Change the printing notice, rebuild and try the old and new search terms. For a model-backed comparison, [run MiniLM](examples/node-semantic/README.md) with a separately approved pack. Compare a paraphrase with an unrelated question and inspect the returned passage before treating it as evidence.

If the demo fails, check the source with `./lait readiness --demo`. For automation, add `--json` to the demo command and check for `"verified":true` and a successful exit.

## Choose a starting point

For a checklist tailored to your project, run `./lait setup --goal dotnet`. Replace `dotnet` with `demo`, `electron` or `explorer` to see that route’s prerequisites and next steps. Setup prints instructions without installing anything.

| I want to… | Start here |
|---|---|
| Build a small search app | Preview `./lait new search --framework dotnet`, then [create and validate a starter](docs/starters.md). In its folder, `./run.ps1 -Query 'blue box'` finds the returns notice. |
| Work with a coding agent | [Install one project skill](#try-it-in-a-project) and ask for a plan before editing. |
| Keep my existing app | [Preview a reversible source change](#extend-an-existing-app) or [copy the .NET or JavaScript library](docs/components.md). |
| Compare local models | [Verify a model pack](#choose-a-runtime-and-verify-a-model-pack) and [run MiniLM on the CPU](examples/node-semantic/README.md). |
| Explore a native Windows app | [Build Local AI Explorer](#explore-the-apps) to inspect sources, compare runs and preview integration code. |

More options: [Developer map](docs/product-map.md) · [All examples](examples/README.md) · [Compatibility](docs/compatibility.md) · [Offline field guide](site/index.html) (open the local file in a browser)

## Explore the apps

![Local AI Explorer Home with Explore the log, Playground, Chat and Vision before the first run](site/explorer.png)

**Local AI Explorer** is the WinUI 3 workbench. Choose **Home → Explore the log → Find keywords** to find the ferry time and check the original line. Open **Developer** to copy a starter preview command, or **Performance** to compare completed runs and inspect failures.

Building requires **Windows x64, .NET SDK 11.0.101 and eight separately staged archives**. [Check your local feed](examples/winui-local-ai/README.md), then [build Explorer](examples/local-ai-explorer/README.md). Launch the reviewed build with `./lait examples run explorer --run-local`. Model actions require separate choices.

No build environment yet? Browse the [tutorials](docs/tutorials.md) or open the [performance dashboard](examples/performance-dashboard/index.html) locally to explore recorded results from another run.

## Try it in a project

**Upgrading?** Skill IDs, storage locations, environment variables and project formats changed. Keep your previous checkout and [follow the migration guide](docs/upgrade.md) before installing.

Use the [main skill](plugins/local-ai-toolkit/skills/local-ai-toolkit/SKILL.md) to choose an approach. Add [verification](plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/SKILL.md) or [migration](plugins/local-ai-toolkit/skills/local-ai-toolkit-migrate/SKILL.md) when needed. Review your agent's data policies separately: it may send context to a remote provider even when your app runs locally.

Choose **managed installation or a [manual copy](docs/install.md#project-local-folders)** for each skill. For a managed installation, replace the example path with an existing sample project without that skill. From the toolkit root, preview the destination:

```powershell
$project = 'C:\work\Reader'
./lait agents install --host-name OpenCode --project $project
```

Review the files and backup paths. If you approve, replace `ID` with the **Plan ID** from that preview. If the plan changes, stop and review a fresh preview.

```powershell
./lait agents install --host-name OpenCode --project $project --apply --expected-plan ID
./lait agents verify --host-name OpenCode --project $project
```

Verification checks files. Confirm which copy your host loads, then try this in a fresh conversation with synthetic data:

> Use local-ai-toolkit. Help readers find articles by meaning on a flight. Keep search working without a model. Give me an approach, an alternative and a test before editing or downloading anything.

See [host folders](docs/host-routes.md) and [update, rollback and removal](docs/install.md#verify-update-or-remove). `VSCode` and `VisualStudio` share the `Copilot` destination. Install once.

## Extend an existing app

Keep the app outside this checkout. The first command gives general advice. The second reads one project manifest and root filenames, then shows the proposed adapter, its source hash and an approval ID. Both leave the project unchanged.

```powershell
./lait plan search --project 'C:\work\Reader'
./lait add search --project 'C:\work\Reader' --integrate --plan
```

Follow the [integration walkthrough](docs/integration.md) to apply, connect the caller, test and undo. Without `--integrate`, `add` previews a separate companion project. For a new app, choose a [.NET, Electron or WinUI starter](docs/starters.md).

The [source libraries](docs/components.md) handle changing permissions and cancelled requests. For an asynchronous .NET embedding provider, `PassageSearch.FindSemanticAsync` checks access before each encoding and before returning a hit. You can also [review a caption without saving it](docs/components.md#review-a-caption-without-saving-it). For [live chat](examples/local-chat/README.md), supply a separately running provider.

## Choose a runtime and verify a model pack

Review the catalog and expected files without probing your device:

```powershell
./lait runtime list
./lait models list --json
```

To check files you already have, replace these paths with an approved local folder outside the checkout:

```powershell
./lait models status --directory 'C:\work\models' --json
./lait models verify --model minilm --path 'C:\work\models\minilm.onnx' --json
```

`status` checks five files across three packs. A missing vocabulary affects search and compact; vision can still pass. `verify` checks one graph. Neither downloads files. Matching bytes establish file integrity only. Test runtime availability, placement and output quality separately on your target.

For an upgrade, [stage and validate a model with its index](examples/model-lifecycle/README.md). Check the actual staging directory and the previous revision’s catalog binding before planning a rollback. A healthy active revision can have a stale predecessor.

[Model catalog](docs/catalog.md) · [Local providers](docs/providers.md) · [Storage and memory](examples/deployment-preflight/README.md) · [Device evidence](docs/platform-32.md)

## Get help

Run `./lait help` for common commands or `./lait help --all` for the full list. Check [troubleshooting](docs/troubleshooting.md), [ask a question](https://github.com/kim-fung/local-ai-toolkit/discussions), or [report a bug or suggestion](https://github.com/kim-fung/local-ai-toolkit/issues/new/choose) with fictional data. For security or privacy concerns, [report privately](SECURITY.md).

See the [roadmap](ROADMAP.md) and [contribution guide](CONTRIBUTING.md) to help improve the toolkit.

## License

Original project material is available under the [MIT License](LICENSE). Preserve the applicable [copyright and permission notices](NOTICE.md) with copies or substantial portions. See [third-party notices](THIRD-PARTY-NOTICES.md) for example sources and licenses. Models, runtimes and datasets retain their own terms. The [distribution review](docs/distribution.md) remains open. Review agent suggestions, generated code and model output before relying on them.

[Changes](CHANGELOG.md) · [Scope and limitations](ROADMAP.md) · [Project artwork](docs/branding/README.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
