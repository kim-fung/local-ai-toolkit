# Local AI Toolkit: where to start

Use Windows, PowerShell 7.4+ and a [copy of the toolkit](../README.md#use-a-model-you-already-have). Run the commands in its folder.

## Start with a model you have

```powershell
./lait models installed --inspect
```

This lists the models that Ollama, LM Studio, Foundry Local and Hugging Face saved on your PC, and a next command for each. It changes nothing. Then [create an app for one](cli.md#create-an-app-for-a-model-you-have) and check that it runs. To compare it with other options, see [ways to run AI on Windows](../README.md#ways-to-run-ai-on-windows).

Prefer a window? Find and try models in [Local AI Explorer](../examples/local-ai-explorer/README.md), then copy the command to create your app.

## No model yet?

```powershell
./lait demo
./lait demo --run-local
./lait new search --framework dotnet
```

The first command shows what the demo will do. The second runs it: expect garage charging in notice 2 and no match for swimming pool. The third shows a .NET search app without writing it. None of these needs a model or an SDK. To get a model, [create a Foundry Local app](starters.md#generate-a-foundry-local-app).

## What runs locally?

On a new machine, start with a [setup checklist](cli.md). These commands print instructions; you decide which steps to run.

```powershell
./lait setup --goal demo
./lait setup --goal dotnet
./lait setup --goal electron
./lait setup --goal explorer
```

If you lack a build tool or model, the demo still works from PowerShell with the trusted source. For an offline handoff, take the complete checkout for CLI work or a [standalone archive](install.md) for agent instructions alone.

| Path | What you need | What the result tells you |
|---|---|---|
| Model-free | The demo above, or **Examples > Search text** in a built [Explorer](../examples/local-ai-explorer/README.md). | A matching line shows keyword retrieval, not inference. |
| Local model | [MiniLM search](../examples/node-semantic/README.md) with separately supplied runtime and model files for a real run. | Check the returned passage against the question. A successful run can still miss the answer. |

## Choose one task

| Goal | First step | What to check |
|---|---|---|
| Add search to an existing app | [Plan an integration](integration.md) | Compare a separate companion with an in-project adapter. Review the caller change and undo steps before writing files. |
| Start a new app | [Preview a starter](starters.md) | Pick a framework and an empty destination. Try the built-in sample before adding a model. |
| Try a working example | [Local AI Explorer](../examples/local-ai-explorer/README.md) | Try a model on your own text and check the sentences it lists. Building the app and running a model are separate steps. |
| Get help from a coding agent | [Choose a host](host-routes.md) and [verify the skill](install.md) | Start with `local-ai-toolkit`. Installing a skill does not install the CLI. |
| Diagnose an unexpected result | [Troubleshoot](troubleshooting.md) | Record the exact build, input, expected result and fallback. Compare with the [support matrix](compatibility.md). |
| Check a pack before loading a model | [List runtimes and check files](catalog.md) | Separate catalog guidance, verified file bytes and actual execution. |
| Keep old suggestions out of a new window | [Review a caption](components.md#review-a-caption-without-saving-it) | Try a late completion, a manual fallback and a permission change. |
| Review a checkout before packaging | [Check the preview](maintainers/preview-checks.md) | Match versions, license copies and local links, then verify each ZIP separately. |

## Go further

- **Commands and examples:** [CLI reference](cli.md) · [Examples](../examples/README.md) · [Archive](../ARCHIVE.md)
- **App design:** [Compare options](providers.md) · [Reusable components](components.md) · [Model catalog](catalog.md). Keep a working stack unless a measured requirement justifies changing it.
- **Evidence:** [What was tested](compatibility.md) · [Target qualification](target-qualification.md). A completed run does not establish answer quality or device placement.

This page describes the latest code. Some commands came after the `1.0.0-beta.6` release; the [changelog](../CHANGELOG.md) lists them under "Unreleased".
