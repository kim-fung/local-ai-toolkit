# Move from a preview to the source beta

Keep the previous trusted checkout available until the replacement passes your checks. Review the [changelog](../CHANGELOG.md), [scope](../ROADMAP.md) and the full revision or independently supplied archive digest. Avoid extracting over an existing project. No background upgrade, model acquisition or system-wide installation is required.

## Existing checkouts and skills

The canonical command is `./lait` (Local AI Toolkit). From the checkout you can also run `./local-ai-toolkit`, `./winai` or `./wlai.ps1`. Keep these scripts beside `lait.ps1`. For automation use `pwsh -NoProfile -NonInteractive -File ./lait.ps1 --version`. All checkout launchers now print `lait 1.0.0-beta.1`. Update scripts that compare the old `winai` prefix or parse suggested commands. Existing JSON schema names such as `winai-demo-1`, environment variables such as `WINAI_MODEL`, .NET namespaces, integration folders and manager history remain unchanged.

Old generated projects have their own launchers. Continue using `./winai` in those folders. New projects use `./lait` and also accept `./winai`. Generate into a separate destination to compare differences. Do not copy a checkout forwarding script into an older generated project.

Windows Local AI was renamed **Local AI Toolkit** in the same GitHub repository. Keep your local folder, history and edits. From an existing Git checkout, inspect `git remote -v`. If `origin` points to the old `kim-fung/windows-local-ai` repository over HTTPS and you approve changing it, run:

```powershell
git remote set-url origin https://github.com/kim-fung/local-ai-toolkit.git
git remote -v
```

For SSH use `git@github.com:kim-fung/local-ai-toolkit.git`. Leave forks and mirrors pointed at their own destinations. Check any separate push URL and local destination guards before using Git. Do not rely on redirects. No Git operation is needed for an extracted source ZIP.

Both checkouts may say `1.0.0-beta.1` during private rehearsal. Compare the full revision or independently verified ZIP digest. The original `windows-local-ai`, `windows-local-ai-verify` and `windows-local-ai-migrate` identifiers, plugin and catalog IDs, ZIP prefixes, `.windows-local-ai/` history and local model folders stay unchanged. Do not install duplicate copies under the new repository name. The updated notice changes every skill's fingerprint. An older intact managed copy can report a checkout difference; use a reviewed update, then verify. For manual copies keep a backup and replace the complete folder. Existing generated projects keep working from their own scripts. A difference in `NOTICE.md` alone may reflect the rename; compare all files before migrating.

## 1. Check the new source

At the new checkout root, in PowerShell 7.4+ on Windows x64:

```powershell
./lait --version
./lait readiness --demo
./lait demo
```

Compare the version with the [README](../README.md). `wlai.ps1` remains a compatibility launcher. After reviewing the adapter and approving execution, run `./lait demo --run-local`. Expect the garage hit and the swimming-pool miss. If anything differs, stop before changing your app. A source ZIP has no Git history; packaging and index checks require a complete Git checkout.

## 2. Choose what you actually installed

| Existing surface | Update | Check or undo |
|---|---|---|
| Toolkit CLI only | Use the new root. Review automation for assumptions about a `-preview` suffix. | Switch back to the previous root. No PATH change is needed. |
| Managed skill | Preview `./lait agents update --host-name OpenCode --project 'C:\work\Reader'` with your actual host and project. Review the plan before `--apply --expected-plan ID`. | [Verify, roll back or remove](install.md#verify-update-or-remove). Check a restored version with its matching checkout. |
| Manual skill | Verify against the original checkout, preserve edits and move the old copy outside all discovery folders. Copy the whole reviewed replacement. | [Compare the complete folder](install.md#project-local-folders). Restore the saved copy if needed. Never use the manager to overwrite it. |
| Generated project | Generate the same task and framework in a **new** folder. Compare changes, including the launcher, scripts, license and notices. Port your edits deliberately. | Use the generated project's own build and tests after editing. Checkout validation rejects customized or older inputs by design. Keep the original directory intact. |
| Copied adapter or SDK | Compare the full [source input list](../src/inputs.json) and [consumer instructions](components.md). Avoid compiling a duplicate search adapter. | Run a hit, a miss, cancellation and revocation through your own caller. Restore its prior source and imports together. [Integration undo](integration.md) applies only to recognized unchanged copies. |

## 3. Recheck optional workloads separately

The project version says nothing about a model's eligibility. Keep existing assets and indexes together, verify the correct graph and companion files, then review [rollback eligibility](../examples/model-lifecycle/README.md) before switching. Never restore an index that would reintroduce revoked documents. Rebuild [Explorer](../examples/local-ai-explorer/README.md) to refresh embedded starter excerpts. Validate any host discovery in a fresh session; a listing alone cannot confirm activation.

The Electron example now rejects model IDs containing `cloud` or `remote` and waits for the configured desktop process to exit. This name check cannot guarantee local execution. Review the provider's configuration separately and keep sensitive input out of trials.
