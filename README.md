# Windows Local AI

Give your coding agent the project context it needs to add local AI to a Windows app, keep an existing integration working, or find out why inference is slow. Start with the feature you want and the constraints your app has to meet.

> Let people search our help articles in their own words. The app has to work on a flight. Show the source for each answer, and say when there isn't enough information.

The agent can help you decide whether search alone is enough, choose a model if you need one, and test the result against questions with known answers. It also checks what happens when a model is missing, a document is restricted or a device lacks an accelerator.

## Add search to an existing app

From the repository root in PowerShell 7 on Windows, replace the sample path with a trusted local .NET or Node project. The first command prints a generic plan without accessing the directory. The second reads one project manifest and checks root filenames. Neither runs the application or changes its files.

```powershell
./winai plan search --project 'C:\work\Reader'
./winai plan search --project 'C:\work\Reader' --inspect-project
```

Follow the [integration walkthrough](docs/integration.md) to review the exact change, add a local search adapter, connect your caller and test rollback. Existing code and dependencies stay under your control. For a separate sample, use the companion route below.

## Start a project or explore a working app

From a trusted checkout in PowerShell 7 on Windows:

```powershell
./winai setup
./winai new knowledge --framework winui --destination 'C:\work\LibraryDesk'
./winai models recommend --task chat --memory 8GB
./winai examples run explorer
```

These commands preview or print guidance. Follow the [starter walkthrough](docs/starters.md) to create a project with `--apply`, build against a trusted local package feed and run the native smoke test. To try [Local AI Explorer](examples/local-ai-explorer/README.md) after building it, run `./winai examples run explorer --run-local`. Use a sample log to compare keyword and semantic retrieval, then check the cited line. Model use is a separate choice.

![Local AI Explorer with a sample field log, chat and vision tasks](site/explorer.png)

Already have an app? `./winai add search --framework dotnet --project 'C:\work\Reader'` previews an independent companion project beside Reader, leaving its source and build inputs alone. [Compare models](docs/catalog.md), [reuse the .NET pipeline](docs/components.md) or [choose your coding agent](docs/host-routes.md).

## Try it in a project

**You can ask for advice without installing an inference runtime or downloading a model.** Choose a non-sensitive project you control. Copy the whole [windows-local-ai folder](plugins/windows-local-ai/skills/windows-local-ai), including `references/` and `scripts/`, to one destination:

| Coding agent | Resulting entry in your project |
|---|---|
| GitHub Copilot CLI | `.github/skills/windows-local-ai/SKILL.md` |
| Claude Code | `.claude/skills/windows-local-ai/SKILL.md` |
| Codex | `.agents/skills/windows-local-ai/SKILL.md` |
| OpenCode | `.opencode/skills/windows-local-ai/SKILL.md` |

Alternatively, from this trusted checkout on Windows with PowerShell 7, preview a managed installation. Replace the path and choose `OpenCode`, `Copilot`, `Claude` or `Codex`.

```powershell
./winai install -HostName OpenCode -Project 'C:\work\MyApp'
```

Review the planned changes, then repeat with `-Apply` to install. Remove `-Apply` before replacing `install` with `doctor` to verify a managed copy or `uninstall` to preview removal. Add `-Apply` only when ready to remove it. The [manager](docs/project-manager.md) retains private rollback history in `.windows-local-ai/`. Keep that folder out of source control. Avoid mixing manual, managed and plugin copies.

Confirm the selected path in the host's skill list and [verify the files](docs/install.md#project-local-folders). Start a fresh conversation and try:

> Use windows-local-ai. Read the project files needed to recommend an offline search approach. Keep our existing platforms working. Explain what to test on the slowest laptop. Don't edit anything or download models.

Look for a reason, a credible alternative and a specific test. If the skill is missing, check folder depth, project trust and duplicate copies. See [installation and recovery](docs/install.md) and [troubleshooting](docs/troubleshooting.md).

## Bring your own stack

Use [Windows ML](plugins/windows-local-ai/skills/windows-local-ai/references/windows-ml.md) to explore hardware acceleration for an ONNX graph, [Foundry Local](plugins/windows-local-ai/skills/windows-local-ai/references/foundry-local.md) for embedded model workflows, or [Windows AI APIs](plugins/windows-local-ai/skills/windows-local-ai/references/windows-ai-apis.md) for supported Windows-managed capabilities.

Already using ONNX Runtime, Ollama, llama.cpp, LM Studio or another local engine? Name it in your request. The agent should work with the runtime you chose, preserve a working implementation and explain any reason to consider switching. The [provider guide](docs/providers.md) and [framework recipes](docs/frameworks.md) cover deployment, local endpoints, offline setup and cross-platform boundaries.

| Ask your agent | What to verify |
|---|---|
| “Our WPF receipt viewer needs selectable text on laptops with and without NPUs.” | Language support, package identity, exact totals and a manual fallback. |
| “Keep Ollama. Make chat work offline without sending notes off this PC.” | The model behind the endpoint, disconnected startup and missing-model behavior. |
| “Add descriptions to our Electron photo editor. Keep macOS working.” | A sentence describing the scene, cancellation and installed behavior on each platform. A category label alone won't do. |
| “Did this classifier run entirely on the NPU?” | Execution evidence for the same request, including fallback and any unobserved operations. |

## Choose a starting point

Start with the main skill. The [plugin and catalog](docs/install.md#choose-the-right-zip) include all three. Each folder can also be used alone.

| Skill | Use it for |
|---|---|
| [windows-local-ai](plugins/windows-local-ai/skills/windows-local-ai/SKILL.md) | Choosing a route, adding a feature or repairing an integration. |
| [windows-local-ai-verify](plugins/windows-local-ai/skills/windows-local-ai-verify/SKILL.md) | Diagnosing incorrect output, latency, device placement or offline behavior. |
| [windows-local-ai-migrate](plugins/windows-local-ai/skills/windows-local-ai-migrate/SKILL.md) | Comparing an incumbent with a replacement, moving one feature or rolling back. |

## Run a local example

From the checkout, try this with Node.js. It uses fictional data and no downloaded model. Compare the results before and after a reader loses access:

```powershell
node examples/local-search/semantic.cjs guest auto maintenance
```

For a project-specific plan, use the [optional CLI](docs/cli.md) from this checkout. These commands print guidance without loading a model or inspecting project files:

```powershell
./winai init -Goal knowledge -HostName OpenCode
./winai diagnose -Issue quality
./winai models compatibility -Model compact -Goal search
```

`./winai` runs [winai.ps1](winai.ps1) from the checkout in PowerShell 7 on Windows. For automation, use `pwsh -NoProfile -File ./winai.ps1 help`. Existing `wlai.ps1` commands still work.

## Explore the applications

For a new native Windows project, start with the [WinUI 3 Office guide](examples/winui-local-ai/README.md). It answers preset questions from three sample notices. Compare keyword lookup with optional local MiniLM retrieval. The `ISearch` interface keeps the model separate from the window.

```powershell
./winai guide -Goal winui
./winai examples run winui            # preview only
./winai examples run winui -RunLocal  # open your trusted local Release build
```

The launcher never downloads or installs the app. Follow the example's build instructions first if the Release output is missing.

| Try this | What to look for |
|---|---|
| [Knowledge Explorer](examples/knowledge-explorer/README.md) | Compare keyword and semantic search, ask Qwen a supported question and verify the cited line. |
| [Receipt Review](examples/receipt-review/README.md) | Correct a misread total in a practice draft and export the reviewed fields. |
| [Private notes](examples/private-notes/README.md) | Extract decisions and open questions, then compare the drafts with their source lines. |
| [Image organizer](examples/image-organizer/README.md) | Find duplicates and compare provisional model captions with your own descriptions. |
| [Local chat](examples/chat-console/README.md) | Stream an answer from a verified local endpoint and cancel a turn. |
| [Performance lab](examples/performance-dashboard/index.html) | Explore recorded cold starts, warm latency, memory and throughput directly in a browser. |

Check each example's prerequisites before execution. For focused experiments:

- [Build a local knowledge assistant](examples/knowledge/README.md) with retrieval, citations and a no-answer path.
- [Test local chat adapters](examples/local-chat/README.md) with simulated endpoints, or [check a Foundry Local binding](docs/foundry-build.md) against a staged SDK.
- [Measure unsupported answers](examples/generation-quality/README.md) and [retrieval errors](examples/retrieval-quality/README.md). All four note-generation configurations, including the [4B GGUF trial](examples/larger-model/README.md), and both hybrid retrieval variants missed their original acceptance criteria.
- [Compare lexical, semantic and hybrid search](examples/document-search/README.md) and [switch model and index together](examples/model-lifecycle/README.md).
- [Run pretrained inference](examples/pretrained/README.md), [test cached text generation](examples/cached-qwen/README.md) or [measure latency and memory](examples/inference-bench/README.md).
- [Explore the complete gallery](examples/README.md) for OCR, image descriptions, streaming, offline setup and recovery.

## Privacy and verification

The skills are instructions. They grant no permissions. Model files, runtime dependencies, examples and development utilities are separate from the skill archives. On-device inference describes the application you build; check your coding agent's own data handling separately. A localhost address or a successful offline run alone cannot establish that no transfer was attempted.
