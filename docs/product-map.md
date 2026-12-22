# Windows Local AI: where to start

Start at the root of a [trusted checkout](../README.md#try-offline-search-without-a-model) on Windows in PowerShell 7.4+. No model, provider or separate SDK is needed for these three steps:

```powershell
./winai demo
./winai demo --run-local
./winai new search --framework dotnet
```

The first command previews the demo. The second compiles the adapter in memory: expect a garage charging match in notice 2 and no swimming pool match. The third previews a .NET starter without writing it. Building is separate. For [WinUI](../templates/winui/README.md), plan for .NET SDK **11.0.101** and [eight staged archives](../templates/winui/feed.csv).

## What runs locally?

On a new machine, start with a [setup checklist](cli.md). These commands print instructions; you decide which steps to run.

```powershell
./winai setup --goal demo
./winai setup --goal dotnet
./winai setup --goal electron
./winai setup --goal explorer
```

If you lack a build tool or model, the demo still works from PowerShell with the trusted source. For an offline handoff, take the complete checkout for CLI work or a [standalone archive](install.md) for agent instructions alone.

| Path | What you need | What the result tells you |
|---|---|---|
| Model-free | The demo above, or the keyword mode in a built [Explorer](../examples/local-ai-explorer/README.md). | A matching line shows keyword retrieval, not inference. |
| Local model | [MiniLM search](../examples/node-semantic/README.md) with separately supplied runtime and model files for a real run. | Check the returned passage against the question. A successful run can still miss the answer. |
| External provider | [Local chat](../examples/local-chat/README.md) with a separately running local provider for live replies. | In-memory tests exercise the adapter without testing the provider. |
| Recorded | Open the [performance dashboard](../examples/performance-dashboard/index.html) locally. | The numbers describe previous runs, not your device. |

## Choose one task

| Goal | First step | What to check |
|---|---|---|
| Add search to an existing app | [Plan an integration](integration.md) | Compare a separate companion with an in-project adapter. Review the caller change and undo steps before writing files. |
| Start a new app | [Preview a starter](starters.md) | Pick a framework and an empty destination. Try the built-in sample before adding a model. |
| Try a working example | [Local AI Explorer](../examples/local-ai-explorer/README.md) | Check a cited line against the sample log. Building the app and running a model are separate steps. |
| Get help from a coding agent | [Choose a host](host-routes.md) and [verify the skill](install.md) | Start with `windows-local-ai`. Installing a skill does not install the CLI. |
| Diagnose an unexpected result | [Troubleshoot](troubleshooting.md) | Record the exact build, input, expected result and fallback. Compare with the [support matrix](compatibility.md). |
| Check a pack before loading a model | [List runtimes and check files](catalog.md) | Separate catalog guidance, verified file bytes and actual execution. |
| Keep old suggestions out of a new window | [Review a caption](components.md#review-a-caption-without-saving-it) | Try a late completion, a manual fallback and a permission change. |
| Review a checkout before packaging | [Check the preview](preview-checks.md) | Match versions, license copies and local links, then verify each ZIP separately. |

## Go further

- **Commands and examples:** [CLI reference](cli.md) · [Tutorials](tutorials.md) · [Offline guide](../site/index.html)
- **App design:** [Frameworks](frameworks.md) · [Reusable components](components.md) · [Providers](providers.md) · [Model catalog](catalog.md). Keep a working stack unless a measured requirement justifies changing it.
- **Evidence:** [Recorded measurements](../examples/performance-dashboard/README.md) · [Target qualification](target-qualification.md). A completed run does not establish answer quality or device placement.

Preview target: `0.99.0-preview.1`. Check `./winai --version` for your checkout. This map describes local use, not a published package.
