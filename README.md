<p align="center">
  <img src="site/mark.svg" width="96" height="96" alt="Local AI Toolkit logo">
</p>

<h1 align="center">Local AI Toolkit</h1>

<p align="center">
  <strong>Build Windows apps with AI that runs on the PC.</strong><br>
  Start with a model you already have, or find the option that fits your app.
</p>

<p align="center">
  <a href="https://kim-fung.github.io/local-ai-toolkit/">Website</a> •
  <a href="#use-a-model-you-already-have">Quick start</a> •
  <a href="#ways-to-run-ai-on-windows">Options</a> •
  <a href="#local-ai-explorer">Explorer</a> •
  <a href="#try-it-in-a-project">Agent skills</a> •
  <a href="docs/cli.md">Commands</a> •
  <a href="docs/product-map.md">Docs</a>
</p>

<p align="center"><code>1.0.0-beta.6</code> · Source-only beta · Windows x64 · PowerShell 7.4+ · <a href="LICENSE">MIT</a></p>

![Two Local AI Explorer windows: the home page, and a summary of a made-up note with the sentences to check](site/explorer.png)

There are many ways to run AI on a Windows PC, and this toolkit isn't tied to one. It finds the models you already have, creates a small app that uses one, and helps you choose between other options. Those include Foundry Local, Windows ML and Windows AI APIs, as well as Ollama, LM Studio, llama.cpp and ONNX Runtime.

## Use a model you already have

Ollama, LM Studio, Foundry Local and Hugging Face each keep models in their own folder. The toolkit looks in the usual places for all four. It can create an app for a chat model from the first three, but not from Hugging Face. The model stays where it is.

You need Windows, PowerShell 7.4+, Git and a .NET SDK: 9 or later for Ollama and LM Studio, 10 or 11 for Foundry Local. `lait` is short for **L**ocal **AI** **T**oolkit.

These steps use the latest code. The beta 6 release does not have `models use --destination` yet.

**1. Find your models.** This reads folders and changes nothing.

```powershell
git clone https://github.com/kim-fung/local-ai-toolkit.git
cd local-ai-toolkit
./lait models installed --inspect
```

```text
Ollama
  qwen3:1.7b  |  1.3 GB  |  GGUF, qwen3
    Should run in Ollama.
    Next: ./lait models use --id ollama:qwen3:1.7b
```

**2. Create an app for one of them.** Use the ID from your list and add a folder. Without `--apply` you only see what it would do.

```powershell
$app = "$HOME\MyApp"   # a new folder inside one that exists
./lait models use --id ollama:qwen3:1.7b --destination $app --apply
```

**3. Test it.** For Ollama or LM Studio, start its server first. For Foundry Local, run `& $app/build.ps1` first, which downloads about 270 MB of packages.

```powershell
& $app/run.ps1 check                       # sends one short message and shows the reply and time
& $app/run.ps1 summarize $app/sample.txt   # shortens a note and points at likely mistakes
```

**4. Make it yours.** The instruction for the model starts with "Shorten this text". Change it, for example to "List only the tasks in this text", and run `summarize` again.

- **Ollama or LM Studio:** it is in `Program.cs`. `run.ps1` rebuilds the app for you.
- **Foundry Local:** it is in `LocalFoundry.cs`. Run `& $app/build.ps1` before you try it.

If LM Studio's name for the model is not clear, the app lists the names it offers. Put the right one in `model.json` in the new folder.

The app is a normal .NET project you can edit. "Should run" comes from the file type, so `check` is the real test. To get code for an app you already have, leave out `--destination`.

**Try two models on your own notes.** Put some `.txt` files in a folder, and use the names from `& $app/run.ps1 models`:

```powershell
./lait evaluate summarize --project $app --model MODEL --other MODEL --notes C:\path\to\notes --show-text --run-local
```

This shows the time, the memory used by the app and every summary, so you can judge them yourself. It cannot tell you which summary is right. Without `--show-text`, your notes and file names stay out of the report. Ollama and LM Studio can also be set up to use online models, so check that before you use private text.

Small models get facts wrong. [Read what we found](templates/foundry/README.md#what-was-tested) before you trust a summary.

## Ways to run AI on Windows

Start from what your app needs. You can combine these, and switch later.

| You want to | Look at | Good to know | In this toolkit |
|---|---|---|---|
| Keep using a model you have in Ollama or LM Studio | **Ollama**, **LM Studio** | Quick to start. Your users need that app too, with its server running. | [Create an app](#use-a-model-you-already-have). Tested for real on a CPU with both, but not with LM Studio's desktop app. |
| Add chat or summaries without asking users to install another app | **Foundry Local** | Its library goes inside your app and downloads a model from its catalog. | [Create an app](docs/starters.md#generate-a-foundry-local-app). Tested for real on a CPU and one NPU. |
| Run your own ONNX model on a CPU, GPU or NPU | **Windows ML** | Windows can download and update the hardware support. You handle the input and output. | [Choose hardware](examples/windows-ml-providers/README.md). Tested for real on a CPU, and on the GPU and NPU of one PC, with a tiny model. |
| Use AI that Windows provides, such as reading text in a picture | **Windows AI APIs** | No model to choose or ship, though Windows may download one. Most need a Copilot+ PC, and [support differs by feature](https://learn.microsoft.com/windows/ai/apis/#supported-hardware). | [Code for three tasks](examples/windows-ai-operations/README.md), not a finished app. **Experimental:** it compiles, but we have not run it on a real device yet. |
| Ship a GGUF model, or use the same runtime on other systems | **llama.cpp**, **ONNX Runtime** and others | Most control, and more for you to package and update. | [Comparison guide](docs/providers.md). No starter. |
| Find exact words, codes or totals | **No model** | Ordinary code is faster and gives the same answer every time. | [Search starter](docs/starters.md) |

Not sure? The [comparison guide](docs/providers.md) covers more cases, and the [agent skills](#try-it-in-a-project) can suggest an approach for your project. If what you use now works well, you may not need to change it.

## Try offline search without a model

No model yet? This needs only Windows, PowerShell 7.4+ and Git.

```powershell
./lait demo              # shows what will run
./lait demo --run-local  # runs it
```

Expected output:

```text
garage charging: Charging is available in the garage. [notice 2]
swimming pool: No matching notice.
```

This is plain keyword search over three made-up notices, not AI. It shows your setup works and gives you something to compare a model with. The miss is correct: no notice mentions both "swimming" and "pool". If it fails, run `./lait readiness --demo`.

To get a model, use any of the [options above](#ways-to-run-ai-on-windows). For example, [create a Foundry Local app](docs/starters.md#generate-a-foundry-local-app). It shows each model's size and license, and downloads only when you say yes.

## What else is here

| Part | Use it to |
|---|---|
| **[Local AI Explorer](#local-ai-explorer)** | Find and try your saved models in a Windows app |
| **[Agent skills](#try-it-in-a-project)** | Teach your coding agent to build and check local AI features |
| **[MCP server](mcp/README.md)** | Let your agent see which models you have. Read-only |
| **[Add to an existing app](#extend-an-existing-app)** | Preview one file that adds search or Foundry Local summaries |
| **[Copyable code](docs/components.md)** | Take single C# or JavaScript files |
| **[Examples](examples/README.md)** | See complete samples, including Windows ML, Foundry Local and Windows AI APIs. Older ones are in the [archive](ARCHIVE.md) |

Your models are never changed. The toolkit downloads no model unless you ask an app to, and never switches to a cloud service. Commands that change files or run code default to a preview.

## Local AI Explorer

A Windows 11 app that finds and tries your models, then gives you the command or code to use one.

- **My models:** find the models on your PC, see what each can be used for, and get the command and code to use one
- **Try a model:** summarize your own text, ask a question or find fields such as a name and a date, with Ollama, LM Studio or Foundry Local. Compare two models side by side. Sentences a small model could get wrong are listed next to the summary
- **This PC:** see your processor, memory, GPU and NPU, and what they mean for local AI
- **Examples:** search text and look at pictures, with and without a small model

You build it yourself; there is no ready-made download. You need the .NET 10 or 11 SDK and eight packages. [Build Explorer](examples/local-ai-explorer/README.md), then open it with `./lait examples run explorer --run-local`. You can also [make a ZIP](examples/local-ai-explorer/README.md#make-a-zip-to-run-elsewhere) that includes .NET. It is not signed, so Windows may warn about it.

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

## Extend an existing app

Replace the path with your own project folder. It must exist and have a `.csproj` or `package.json` at its root.

```powershell
./lait plan search --project 'C:\work\Reader'
./lait add search --project 'C:\work\Reader' --integrate --plan
```

The first command gives advice. The second shows the file it would add and an approval ID, without changing your project. The [integration walkthrough](docs/integration.md) covers applying, connecting, testing and undoing it.

Adapters exist for search, chat, summarize, knowledge, OCR, extraction, classification, caption, transcription and embeddings. Search works by itself. Summarize, chat and knowledge work with Foundry Local when you add `--provider foundry` to a .NET app. For the rest, you supply the model or runtime yourself.

## Project status

This is a public beta with source code only. Most tests ran on the CPU of one Windows x64 PC, and some on the NPU and GPU of one Snapdragon PC. The Ollama and LM Studio app was tested with one real model in both, but only with LM Studio's background app, not its desktop app. Intel and AMD NPUs and Windows AI APIs are untested. The [compatibility page](docs/compatibility.md) has every result, including the failures.

Coming from a preview? Names and formats changed, so follow the [upgrade guide](docs/upgrade.md) first.

## Get help and contribute

- [Ask a question](https://github.com/kim-fung/local-ai-toolkit/discussions) or [report a bug or idea](https://github.com/kim-fung/local-ai-toolkit/issues/new/choose), using made-up data
- [Report security or privacy problems privately](SECURITY.md)
- [Troubleshooting](docs/troubleshooting.md) · [Contributing](CONTRIBUTING.md) · [Roadmap](ROADMAP.md) · [Changelog](CHANGELOG.md)

## License

Original work is [MIT licensed](LICENSE). Keep the [notices](NOTICE.md) with copies. Examples, models and runtimes may carry [their own terms](THIRD-PARTY-NOTICES.md), and the [distribution review](docs/distribution.md) remains open. Review generated code and model output before relying on it.

This is an independent project, not affiliated with or endorsed by Microsoft. Windows is a trademark of the Microsoft group of companies. [About the artwork](docs/branding/README.md).
