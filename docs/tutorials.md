# Windows local AI tutorials

Start with the outcome you need. For a first desktop app, try **1**. For a headless exercise without model files, try **5** or **11**. If you already have a provider, start at **12**.

| Walkthrough | What you'll have at the end |
| --- | --- |
| [1. Build a first WinUI app](tutorials/01-winui.md) | An office guide with a predictable no-match path |
| [2. Find a notice by meaning](tutorials/02-search.md) | A comparison against keyword search |
| [3. Keep document search current](tutorials/03-documents.md) | A stale-index test and recovery procedure |
| [4. Try a local language model](tutorials/04-llm.md) | Three separately scored generation checks |
| [5. Test an Electron image service](tutorials/05-electron.md) | A worker lifecycle test without a desktop session |
| [6. Check image captions](tutorials/06-captions.md) | A two-image grounding check |
| [7. Correct and export a receipt](tutorials/07-receipts.md) | A reviewed synthetic JSON record |
| [8. Plan a Foundry Local batch](tutorials/08-foundry.md) | A two-note acceptance test with an isolation gate |
| [9. Check a Windows ML graph](tutorials/09-windows-ml.md) | A hand-checkable classifier result |
| [10. Compare CPU, GPU and NPU](tutorials/10-devices.md) | A placement and fallback test matrix |
| [11. Preflight offline packages](tutorials/11-offline.md) | A fleet release decision and rollback exercise |
| [12. Migrate one operation](tutorials/12-migration.md) | A reversible provider comparison |
| [13. Diagnose missing assets](tutorials/13-troubleshooting.md) | A first-failure report and retry criterion |
| [14. Set a quality gate](tutorials/14-quality.md) | Separate retrieval and generation verdicts |
| [15. Onboard a coding agent](tutorials/15-agent.md) | A project-scoped discovery and behavior check |

## Before you start

Use PowerShell 7 on Windows at the root of a trusted checkout. `./winai` resolves to the [project script](../winai.ps1), not a globally installed command. See the [CLI reference](cli.md) for grants and exit codes. Follow each linked example's architecture, cache and version requirements. Stop on missing prerequisites; these tutorials don't require automatic acquisition.

**Checked** identifies commands exercised for these pages without model execution. A preview only checks the request. **Example evidence** comes from the linked project, not a fresh run on your machine. **Exercise** describes what to do and expect, not a verified result. Use synthetic inputs only. Obtain approval separately for inspection, file changes, builds, launches, inference, profiling and retention. Never infer permission to install, download, publish, use a network service or send data to a coding host. If approval is missing, stop at the preview or review the linked source.
