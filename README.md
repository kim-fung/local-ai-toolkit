<p align="center">
  <img src="site/mark.svg" width="96" height="96" alt="Local AI Toolkit logo">
</p>

<h1 align="center">Local AI Toolkit</h1>

<p align="center">
  <strong>Local AI for your Windows apps.</strong><br>
  Agent skills, a command line, starter projects and an app to try it in.
</p>

<p align="center">
  <a href="https://kim-fung.github.io/local-ai-toolkit/">Website</a> ·
  <a href="#try-offline-search-without-a-model">Quick start</a> ·
  <a href="#try-it-in-a-project">Agent skills</a> ·
  <a href="#local-ai-explorer">Explorer</a> ·
  <a href="#the-lait-command-line">CLI</a> ·
  <a href="examples/README.md">Examples</a> ·
  <a href="docs/product-map.md">Docs</a>
</p>

<p align="center"><code>1.0.0-beta.5</code> · Source-only beta · Windows x64 · PowerShell 7.4+ · <a href="LICENSE">MIT</a></p>

![Two Local AI Explorer windows: the home page, and a made-up note summarized on the CPU with sentences to double-check](site/explorer.png)

Build Windows features with Windows ML, Foundry Local, Windows AI APIs or ONNX Runtime. Work with your own coding agent, or start from a project that already runs.

## What's in the toolkit

| Product | Use it to | Start here |
|---|---|---|
| **[Agent skills](#try-it-in-a-project)** | Have your coding agent choose, build, check and migrate local AI features | `./lait agents install` |
| **[`lait` CLI](#the-lait-command-line)** | Create projects, add features to an app and check model files | `./lait help` |
| **[Local AI Explorer](#local-ai-explorer)** | Try local chat, summaries, search and vision in a native app, find the models already on your PC, and see what it can run | [Build it](examples/local-ai-explorer/README.md) |
| **[MCP server](mcp/README.md)** | Let your agent look up models, see which are already on your PC, check files and preview changes, read-only | [Set it up](mcp/README.md) |
| **[Starters](docs/starters.md)** | Begin a new Foundry Local, .NET, Electron or WinUI app | `./lait new summarize` |
| **[Components](docs/components.md)** | Copy C# or JavaScript search and caption code into your app | [Read the guide](docs/components.md) |
| **[Examples](examples/README.md)** | Study document search, meeting notes, image tools, benchmarks and more | [Browse](examples/README.md) |

Nothing downloads a model, installs a tool or falls back to a cloud service on your behalf. Commands that change files or run code show a preview first.

## Try offline search without a model

You need Windows, PowerShell 7.4+ and Git. `lait` is short for **L**ocal **AI** **T**oolkit.

```powershell
git clone https://github.com/kim-fung/local-ai-toolkit.git
cd local-ai-toolkit
./lait demo              # shows what will run
./lait demo --run-local  # runs it
```

Expected output:

```text
garage charging: Charging is available in the garage. [notice 2]
swimming pool: No matching notice.
```

This is plain keyword search over three made-up notices, not AI. It confirms your setup works and gives you a baseline to compare a model against. A miss is a correct answer: no notice mentions both "swimming" and "pool".

For scripts, use `./lait demo --run-local --json`. If something fails, run `./lait readiness --demo`.

**Next:** [start an app with a real language model](docs/starters.md#generate-a-foundry-local-app), [install a skill for your agent](#try-it-in-a-project), or [add AI to an app you already have](#extend-an-existing-app).

## Try it in a project

Three skills teach your coding agent how to build local AI on Windows.

| Skill | Ask it to |
|---|---|
| [`local-ai-toolkit`](plugins/local-ai-toolkit/skills/local-ai-toolkit/SKILL.md) | Choose an approach and build the feature |
| [`local-ai-toolkit-verify`](plugins/local-ai-toolkit/skills/local-ai-toolkit-verify/SKILL.md) | Diagnose poor quality, slow runs or CPU, GPU and NPU placement |
| [`local-ai-toolkit-migrate`](plugins/local-ai-toolkit/skills/local-ai-toolkit-migrate/SKILL.md) | Switch model or provider, with a way back |

Replace the path with your own project folder, which must already exist, and preview the install:

```powershell
$project = 'C:\work\Reader'
./lait agents install --host-name Copilot --project $project
```

Review the files it lists. To go ahead, paste the 64-character **Plan ID** from the preview when asked:

```powershell
$id = Read-Host 'Plan ID'
./lait agents install --host-name Copilot --project $project --apply --expected-plan $id
./lait agents verify --host-name Copilot --project $project
```

Add `--skill local-ai-toolkit-verify` or `--skill local-ai-toolkit-migrate` to all three `./lait` commands to install the other skills. Installing also creates a `.local-ai-toolkit/` history folder in your project; keep it out of source control.

| Your agent | `--host-name` | Installs to |
|---|---|---|
| GitHub Copilot CLI, VS Code, Visual Studio | `Copilot`, `VSCode` or `VisualStudio` | `.github/skills/` |
| Claude Code | `Claude` | `.claude/skills/` |
| Codex | `Codex` | `.agents/skills/` |
| OpenCode | `OpenCode` | `.opencode/skills/` |

Prefer a plugin or a manual copy? See [installation](docs/install.md). Support varies by agent; check [what has been tested](docs/host-routes.md). Your agent may send code to a remote model even when your app runs locally, so review its data policy.

Then try a prompt like this:

> Use local-ai-toolkit. Help readers find articles by meaning on a flight. Keep search working without a model. Give me an approach, an alternative and a test before editing or downloading anything.

## Microsoft Foundry on Windows

The main skill includes a guide for each part of [Microsoft Foundry on Windows](https://learn.microsoft.com/windows/ai/overview), covering when to use it, setup, fallback and testing.

| Technology | Skill guide | Sample | Tested so far |
|---|---|---|---|
| **Windows ML**: run your own ONNX models | [Guide](plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ml.md) | [Choose hardware](examples/windows-ml-providers/README.md) | Real CPU, GPU and NPU runs with a tiny model, and fallback to CPU. The GPU and NPU were on one Snapdragon PC |
| **Foundry Local**: run catalog language models | [Guide](plugins/local-ai-toolkit/skills/local-ai-toolkit/references/foundry-local.md) | [Short sample](examples/foundry-local-starter/README.md) or [full app](docs/starters.md#generate-a-foundry-local-app) | Real CPU runs. A 2B model got 16 of 20 test notes fully right, a 0.5B model 6. Works offline with a downloaded CPU model. An NPU model ran on one Snapdragon PC but [made more mistakes](templates/foundry/README.md#on-a-snapdragon-pc) |
| **Windows AI APIs**: built-in OCR, image description, Phi Silica | [Guide](plugins/local-ai-toolkit/skills/local-ai-toolkit/references/windows-ai-apis.md) | [Three operations](examples/windows-ai-operations/README.md) | Compiles. Workflow simulated, no device run |

Device and packaging requirements differ by API. See [compatibility](docs/compatibility.md) before you commit to one.

## Local AI Explorer

A native Windows 11 style app for seeing what local AI can do on your PC.

- **Knowledge:** search your own text and compare keyword matches with MiniLM, with the source line cited
- **Chat and Playground:** compare two small Qwen models on the same prompt
- **Foundry Local:** summarize text or chat with a model already on your PC, with sentences to double-check listed beside the answer
- **My models:** find the models that Foundry Local, LM Studio, Ollama and Hugging Face already saved on your PC, with steps and code to use one in your app
- **Model storage:** see each model's folder, size and license, and confirm before downloading another
- **This PC:** see your processor, memory, GPU and NPU, and what they mean for local AI
- **Vision:** label and caption sample drawings or your own picture
- **Performance and Developer:** review run timings and copy starter commands

The manual tools need no model. Model features run on the CPU.

> [!IMPORTANT]
> There is no ready-made download. You can build Explorer and [make an unsigned ZIP](examples/local-ai-explorer/README.md#make-a-zip-to-run-elsewhere) that includes .NET. Building needs .NET SDK 11.0.101 and eight NuGet packages. `pwsh -NoProfile -File examples/winui-local-ai/get-feed.ps1` lists them and their licenses without downloading; add `-Download` to fetch them from nuget.org and check each against its pinned hash, or `-Source` to use your own package feed.

[Build Explorer](examples/local-ai-explorer/README.md), then open it with `./lait examples run explorer --run-local`.

## The `lait` command line

| Task | Command |
|---|---|
| Get help | `./lait help` or `./lait help --all` |
| See requirements | `./lait setup --goal dotnet` |
| Preview a new app | `./lait new search --framework dotnet` |
| Get advice for a feature | `./lait plan search --project PATH` |
| Preview adding it to your app | `./lait add search --project PATH --integrate --plan` |
| Preview adding Foundry Local summaries | `./lait add summarize --project PATH --integrate --provider foundry --plan` |
| List runtimes and models | `./lait runtime list` and `./lait models list` |
| List models already on your PC | `./lait models installed --inspect` |
| Get steps and code to use one | `./lait models use --id ID` |
| Check a model file | `./lait models verify --model minilm --path FILE` |
| Compare models on tricky notes | `./lait evaluate summarize --project PATH --model ID --other ID` |
| Check search quality | `./lait evaluate retrieval` |

`./local-ai-toolkit` is the long form. See the [CLI reference](docs/cli.md) for every option.

## Extend an existing app

Replace the path with your own project folder. It must exist and have a `.csproj` or `package.json` at its root.

```powershell
./lait plan search --project 'C:\work\Reader'
./lait add search --project 'C:\work\Reader' --integrate --plan
```

The first command gives advice. The second shows the file it would add and an approval ID, without changing your project. The [integration walkthrough](docs/integration.md) covers applying, connecting, testing and undoing it.

Adapters exist for search, chat, summarize, knowledge, OCR, extraction, classification, caption, transcription and embeddings. Search works by itself. Summarize, chat and knowledge work with Foundry Local when you add `--provider foundry` to a .NET app. The rest are thin interfaces: you supply the model or runtime.

## Project status

This is a first public beta. It ships source code only: no installer, models, runtimes or hosted service. The core tested path is Windows x64 with the .NET search starter and search integration. Everything else has its own evidence level in the [compatibility matrix](docs/compatibility.md).

Coming from a preview? Names and formats changed, so follow the [upgrade guide](docs/upgrade.md) first.

## Get help and contribute

- [Ask a question](https://github.com/kim-fung/local-ai-toolkit/discussions) or [report a bug or idea](https://github.com/kim-fung/local-ai-toolkit/issues/new/choose), using made-up data
- [Report security or privacy problems privately](SECURITY.md)
- [Troubleshooting](docs/troubleshooting.md) · [Contributing](CONTRIBUTING.md) · [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md)

## License

Original work is [MIT licensed](LICENSE). Keep the [notices](NOTICE.md) with copies. Examples, models and runtimes may carry [their own terms](THIRD-PARTY-NOTICES.md), and the [distribution review](docs/distribution.md) remains open. Review generated code and model output before relying on it.

This is an independent project, not affiliated with or endorsed by Microsoft. Windows is a trademark of the Microsoft group of companies. [About the artwork](docs/branding/README.md).
