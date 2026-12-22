# Windows Local AI: where to start

From a trusted checkout on Windows, open PowerShell 7 at the repository root. Start with [winai.ps1](../winai.ps1). These commands print help and a checklist without installing anything:

```powershell
./winai.ps1 help
./winai.ps1 setup
```

## Choose one task

| I want to… | First step | What to check |
|---|---|---|
| Add search to an existing app | [Plan an integration](integration.md) | Compare a separate companion with an in-project adapter. Review the caller change and undo steps before writing files. |
| Start a new app | [Preview a starter](starters.md) | Pick a framework and an empty destination. Try the built-in sample before adding a model. |
| Try a working example | [Local AI Explorer](../examples/local-ai-explorer/README.md) | Check a cited line against the sample log. Building the app and running a model are separate steps. |
| Get help from a coding agent | [Choose a host](host-routes.md) and [verify the skill](install.md) | Start with `windows-local-ai`. Installing a skill does not install the CLI. |
| Diagnose an unexpected result | [Troubleshoot](troubleshooting.md) | Record the exact build, input, expected result and fallback. Compare with the [support matrix](compatibility.md). |

## Go further

- **Commands and examples:** [CLI reference](cli.md) · [Tutorials](tutorials.md) · [Offline guide](../site/index.html)
- **App design:** [Frameworks](frameworks.md) · [Reusable components](components.md) · [Providers](providers.md) · [Model catalog](catalog.md). Keep a working stack unless a measured requirement justifies changing it.
- **Evidence:** [Recorded measurements](../examples/performance-dashboard/README.md) · [Target qualification](target-qualification.md). A completed run does not establish answer quality or device placement.

Preview target: `0.33.0-preview.1`. Check `./winai.ps1 --version` for your checkout. This map describes local use, not a published package.
