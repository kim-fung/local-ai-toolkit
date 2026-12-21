# Local image captions: Electron service boundary

Run from this folder with installed Node (checked with v26.15.1):

```sh
node --test service.test.cjs
```

No install, network, image files or UI. The tests exercise the **real main-process handlers** in `service.cjs`, host cleanup and renderer selection with a fake IPC registry, synthetic window identities and a manually settled **fake backend**. Its strings are test markers, not image descriptions. No Electron runtime, worker, model, device placement or caption quality is tested.

## Host wiring (illustrative, not run)

Use an existing trusted editor with a standard, secure, app-owned `app://editor` protocol serving only packaged content. Do not register arbitrary paths or remote content. The example fails closed unless the top frame reports exactly the expected origin and document URL. Check both in the pinned host; don't accept opaque origins. Configure the window with `sandbox: true`, `contextIsolation: true`, `nodeIntegration: false` and an absolute `preload` path in `webPreferences`. Restrict navigation, new windows, scripts and network destinations in the host.

In the host's CommonJS main module, call `const authorizeEditor = bindImages(describeLocal)` once. After the trusted document loads and **before** enabling caption requests, call `const cleanup = authorizeEditor(win, allowedAssets)`. Call `cleanup()` immediately on scope or account changes. It is safe to repeat. Recheck access before reauthorizing. The helper removes the previous listeners and revokes the grant for that WebContents before replacing it. Navigation, renderer loss and destruction also trigger cleanup.

```js
const { ipcMain } = require('electron');
const { install } = require('./service.cjs');
const { createAuthorizer } = require('./host.cjs');

function bindImages(describeLocal) {
  return createAuthorizer(install(ipcMain, describeLocal));
}
```

In the sandboxed preload file, expose only these two methods, not IPC or a channel parameter:

```js
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('images', {
  describe: id => ipcRenderer.invoke('images:describe', id),
  cancel: () => ipcRenderer.invoke('images:cancel')
});
```

In the renderer module, create one selector per window. Call `await select(id)` on selection or `await select(null)` to cancel. Transport errors become `unavailable` before the revision check, so stale failures and stale successes both return `undefined`:

```js
import { createSelector } from './selection.mjs';
const select = createSelector(window.images);
```

Ignore `undefined` and treat `ok.caption` as untrusted plain text for human review. Never overwrite authored alt text. `denied` leaves work unchanged; `cancelled` has no caption. A valid selection cancels prior work in that window even if both global slots are occupied (`busy`, no queue; retry explicitly). Cancellation signals the adapter immediately but the original promise and slot wait for settlement. A hung adapter can exhaust capacity: require a worker deadline and confirmed termination before settling, not just a timer racing inference.

`allowedAssets` is a main-owned Map from opaque IDs (1–64 ASCII letters, digits, `_` or `-`) to immutable local handles. The service snapshots its entries. Never derive a path from an ID. `describeLocal(handle, { signal, device: 'cpu' })` must dispatch off the main thread, enforce local-only CPU execution and return a nonblank caption of at most 500 UTF-16 units. Reject if assets are missing or invalid; failures become `unavailable`. No automatic download, upload, telemetry, remote fallback or provider switching. The adapter is trusted code, not sandboxed by this contract. Prefer a qualified existing cross-platform worker over another runtime; keep manual descriptions if none qualifies.

## Manual host checklist (all open)

- [ ] Record packaged build, Electron version, OS/architecture and adapter/model revisions and rights. Launch installed Windows and Mac builds separately; verify worker assets and no unconditional platform-specific imports.
- [ ] Check main-frame origin, isolation and preload exposure. Try a sibling window, child frame, unknown ID, reload, close and renderer loss. Confirm revocation and no cross-window result or cancellation.
- [ ] Validate handle ownership, file type, byte and decoded pixel limits before expensive processing. With approved synthetic fixtures, reject corrupt/oversize input and compare two text-free scenes with similar objects but different actions. Check subject/action accuracy, not just labels.
- [ ] Switch rapidly, cancel, saturate both slots and terminate a stuck worker. Check responsiveness, stale replies, slot recovery and preservation of edits.
- [ ] With authorization, trace attempted egress and repeat with networking denied on clean first use and cached restart. Check missing assets, refused provisioning, logs and crash reporting. Verify actual execution with request-correlated traces, not the CPU option alone.
