# Preview and authorize pretrained assets

Run from the checkout root in PowerShell 7. These commands need no pack, environment probe or network:

```powershell
pwsh -NoProfile -NonInteractive -File examples/pretrained/test-acquisition.ps1
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Task Vision
```

The first command simulates prerequisites and reservations in memory. The second lists the selected [manifest](assets.json) entries. Supplying `-Directory` opts into checking that specific local path (including fixed-drive and link safety), existing hashes, interrupted files and any prior ledger. Choose a private, persistent, unsynced local directory outside the checkout, without other writers. Substitute your approved path:

```powershell
$assets = 'C:\Evaluation\vision-grant-01'
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory $assets -Task Vision
```

## Read-only prerequisite check

Only after permission to inspect the machine and cached dependencies:

```powershell
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory $assets -Task Vision -Preflight
```

`-Preflight` checks native Windows x64, x64 PowerShell, SSE2 and, for Compact, Compare or All, AVX2. It verifies three cached DLLs against the [runner pins](../ort-runtime.ps1) and checks for dotnet.exe, SDK 11.0.101 csc.dll, and 11.0.1 reference and runtime files. Disk estimates include missing payload plus 1 MiB in the destination and selected assets plus copied DLLs and 64 MiB scratch in temporary storage, combined on a shared volume. These are conservative planning allowances. Write access, available RAM, tool integrity, runtime loading and inference remain untested. No installation, restore, compilation, model execution, file creation or network request occurs during preview or standalone preflight. A failed check stops acquisition. `preflight.ps1` contains helper functions; use `acquire.ps1 -Preflight` to invoke them.

## Separate download authorization

Preview by omitting `-Download`. Unknown options (including `-WhatIf`) stop at parameter binding, before inspection or reservation.

Review sources, redirects, terms, permitted use, retention and connectivity first. The examples below illustrate a hypothetical **14,027,921-byte cumulative grant** for Vision including one extra label attempt. No previous grant or example command confers permission. Use the approved total (maximum 250,000,000), and include **all** prior charges under that grant, even failed trials elsewhere. If the total is unknown, stop and reconcile it with the owner.

First transfer only, assuming zero previous charges and explicit permission:

```powershell
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory $assets -Task Vision -Preflight -MaxBytes 14027921 -PriorBytes 0 -StartAuthorization -Download
```

`-Download` requires fresh preflight and both byte counts every time. `-StartAuthorization` creates `.acquisition-v1` once in the selected directory. Use one directory and ledger for the entire grant across tasks and attempts. Keep the ledger even if removing assets. The script checks the whole missing set fits, then exclusively holds the ledger during transfers. Before each request for a new file it flushes a reservation for that file's full manifest length. A failure, interruption or bad digest retains that charge. Unattempted files cost nothing. Existing verified files are reused. There is no automatic retry. The budget covers attempted artifact payloads; transport overhead, redirects and error bodies require separate network controls.

**Partial retry example:** the 13,964,571-byte graph succeeded and the 31,675-byte labels failed halfway. The ledger now reports 13,996,246 charged and 31,675 remaining. Verify the directory again, then only with renewed retry permission use the recorded total and omit `-StartAuthorization`:

```powershell
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory $assets -Task Vision
pwsh -NoProfile -File examples/pretrained/acquire.ps1 -Directory $assets -Task Vision -Preflight -MaxBytes 14027921 -PriorBytes 13996246 -Download
```

Another failure exhausts this grant. A repeated start, stale total, changed cap or insufficient balance blocks further transfer. For `.partial-*`, stop all writers, reconcile the ledger and quarantine incomplete files outside the pack before retrying. The ledger depends on trusted private storage. It cannot detect deletion, rollback, separate directories or out-of-band spending. Stop on missing or damaged records or external spending and reconcile independently; never reset the ledger to regain allowance. Execution stays separate through [run.ps1](run.ps1).
