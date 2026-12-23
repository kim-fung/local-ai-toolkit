# Local image captions: Electron service boundary

**Experiment.** See [all examples](../README.md).

## Run a suggestion review without Electron

From this folder, with Node and no install:

```sh
node review.mjs
node --test ../../src/javascript/captions.test.mjs
```

[review.mjs](review.mjs) connects two synthetic editors to the real `service.cjs` handlers through an in-memory IPC registry. The worker deliberately ignores abort. The example checks replacement, a late reply, a private worker failure, an explicit retry, an edited manual suggestion and closing a window. Expect `Synthetic caption review passed.` Nothing opens a window, reads photos, starts inference, contacts a provider or saves an edit.

Use one [caption session](../../src/javascript/captions.mjs) per window **instead of** the basic selector below for the [review policy](../../docs/tutorials/06-captions.md). Keep the session in trusted application code. Supply plain data records and these callbacks to `createCaptionSession({ current, describe, publish })`:

- `session.request({ account, item, revision })` snapshots the selection and clears the preview synchronously. Account and immutable asset revision are exact, nonblank strings of at most 256 UTF-16 units each. Item is a granted opaque ID (1-64 ASCII letters, digits, `_` or `-`). The promise resolves to `shown`, `blank` or `cancelled`, never caption text. Don't render from promise completion.
- `current()` synchronously returns `{ account, item, revision, allowed, manual }` from the live editor. Only exact identity and `allowed === true` authorize dispatch and display. Keep manual edits separate from the image revision. Main must still bind the item to that immutable version and enforce access independently.
- `describe(frozenSelection, { token, signal })` invokes one local adapter. The fresh Symbol is local to this request; don't serialize it. Forward abort promptly to that window's ordered cancellation channel. Only an exact `{ status: 'ok', caption }` means **complete**. Only `{ status: 'unavailable' }` permits reading the latest authorized manual text. Both texts must be nonblank and at most 500 UTF-16 units before trimming. Refusal, busy, partial, extra fields, malformed output, cancellation and errors leave the preview blank. Do not retry or change providers automatically.
- `publish(null)` clears; `publish({ token, source, caption })` replaces the preview. Apply this synchronously, before triggering any other selection, with a reliable clear operation. Label `manual` versus `generated`, render as plain text, and leave saving to a separate human action. Don't log text, identities or errors.

Call `session.cancel()` immediately on deselection, account or access changes, even when idle. Call `session.dispose()` before detaching the preview; this also blocks further requests. Revoke main grants on scope changes and close. The session cannot observe changes between callbacks on its own. Cancellation settles the caller without waiting for inference; it does not free a worker slot or replace a host deadline.

**Important:** this service and the basic selector collapse several failures into `unavailable`. Never feed those ambiguous replies directly to the review session. The example uses an explicit trusted capability snapshot for absence only, after checking access. Unknown capability or a service `unavailable` is a failure. Never treat opt-out, denied access or transport failure as evidence of absence.

## Run service and worker tests

Run from this folder with installed Node (checked with v26.15.1):

```sh
node --test service.test.cjs caption.test.cjs
```

No install, network, image files or UI. `service.test.cjs` exercises the main handlers, host cleanup and renderer selection with synthetic windows, a fake IPC registry and manually settled jobs. `caption.test.cjs` also forks **real Node child processes** with synthetic RGB pixels. `stub.cjs` calls the same `worker.cjs` entry function with a fake Transformers runtime. Tests cover settings, IPC, cancellation, deadline, startup failure, generation and disposal errors, invalid output and recovery. The success string is a marker. **Unexecuted:** production runtime import, model assets, native inference, placement, quality, Electron and packaged Windows/Mac operation.

## Startup selection and deployment evidence (0.9)

The default after opt-in is the existing portable CPU pack. For an editor with its own approved Windows accelerator worker, pass these additional **main-process only** settings to `startImages`:

```js
preferWindows: true,
allowCpu: false, // required Windows route; use true only for approved startup fallback
verifyWindows: root => verifiedInstallations.get(root),
verifyCpu: root => verifiedInstallations.get(root)
```

`verifiedInstallations` is a trusted host snapshot prepared before startup, keyed by each pack's own root. No accelerator implementation or verifier ships here. Only Windows x64 and arm64 consult `verifyWindows`. The Windows pilot consults `verifyCpu` synchronously only when fallback is explicitly allowed and the Windows route could not start at selection time. Qualify the CPU pack separately against the deployment gates below and the editor's quality and latency budgets. Each lookup expects this shape for an arm64 process:

```js
{ platform: 'win32', arch: 'arm64', protocol: 1, verified: true, localOnly: true, ready: true }
```

| Startup condition | Result |
| --- | --- |
| No opt-in, missing decoder, relative path, `..`, ASAR ancestor or Windows path without a drive letter | Disabled before either pack loads |
| Windows preference and matching approved, ready snapshot | Use `resources/caption-windows/<arch>/node.exe` and adjacent `worker.cjs` |
| Windows pilot (`preferWindows: true`) with missing, throwing, mismatched or unready Windows snapshot, or unsupported architecture | Required (`allowCpu: false`), omitted or nonboolean policy: `unavailable` before CPU load or decode. Preferred (`allowCpu: true`): load CPU only with a matching, verified, local-only, ready snapshot for `resources/caption`. Missing or failed CPU verification disables captioning. |
| Windows preference off, Mac or other portable host | CPU remains the primary route after opt-in when `allowCpu` is omitted or `true`. Other values disable it. No pilot lookups. The approved `resources/caption/caption.cjs` uses `node.exe` on Windows and `node` elsewhere. |
| No eligible pack or CPU factory fails to load | Authorized requests return `unavailable` without decoding. Manual editing remains available. |

For Windows support include `caption.cjs` beside `host.cjs` in the base app as the shared child supervisor. Keep the standalone CPU pack layout below unchanged. Protocol 1 uses one child per request: receive one `{width, height, rgb}` copy via advanced IPC, return one nonblank string (maximum 500 UTF-16 units), dispose and exit successfully. Exit on parent disconnect. Both routes use the same preview bounds, abort handling, 60-second deadline and two service slots held until close. A launch error, provider loss or bad reply after selection yields `unavailable`; no second provider receives the image. Reassess the pack on an approved restart. The `windows` label identifies the chosen adapter only.

**Required acceleration:** `allowCpu: false` blocks switching workers. The Windows worker must also enforce the placement requirement internally and fail on provider loss. Record observed operator placement separately from the selected route using request-correlated traces. Without evidence, placement is **unknown**; keep a strict deployment disabled until qualified.

**Deployment gates:** Before recording `verified`, validate the signed release manifest against the actual immutable root, executable, scripts, native dependencies, model revision, redistribution rights and target architecture. Check canonical paths and reject redirection outside the installation. The path checks in this example are lexical only. Record `localOnly` and `ready` only after offline policy checks and a bounded, isolated capability check for that build and machine. Invalidate stale evidence on changes. Keep platform-specific imports inside the optional child. Exclude the Windows pack from Mac builds. Do not supply the test overrides `platform`, `arch`, `load` or `spawnWorker` in production.

**What the tests prove:** Injected snapshots and loaders exercise target paths (including spaces), policy, mismatches, missing dependencies and fallback. The Windows dispatch test checks the intended executable and entry paths, then substitutes the running Node executable and `stub.cjs` for real IPC. A missing executable exercises startup failure; simulated children exercise delayed close after failed termination. These checks do not inspect installed files, verify signatures, probe hardware or demonstrate acceleration. Installed-build evidence remains open below.

## Optional CPU caption worker (source-checked, real model unexecuted)

Use this candidate only after comparing the editor's current worker, memory budget and distribution rights. Keep manual descriptions available. Nothing here installs packages or fetches weights. The trusted host must explicitly enable this path after approval and user opt-in.

1. In a separate approved staging build, lock `@huggingface/transformers` **3.8.1** and its full dependency tree for each target. Ship a matching standalone Node executable (test baseline **26.15.1**) and native libraries including `onnxruntime-node` **1.21.0** and the resolved `sharp` and libvips binaries for that OS and architecture. Keep the worker unbundled. Sign and verify the executable, scripts, dependency tree and assets outside ASAR; test executable permissions, native loading and macOS signing/notarization in the installed app. Use an app-owned read-only directory, never PATH or renderer input.
2. Stage the approved [Xenova ViT-GPT2 conversion](https://huggingface.co/Xenova/vit-gpt2-image-captioning/tree/077550ae0729f9af280c9d885ea9b0380fc8e815) at the exact revision below. The [public file listing](https://huggingface.co/api/models/Xenova/vit-gpt2-image-captioning/revision/077550ae0729f9af280c9d885ea9b0380fc8e815?blobs=true) on 2026-12-21 included the listed names. The two FP32 graphs alone total 958,465,719 bytes. No model files were downloaded or opened. Verify processor provenance, notices and redistribution rights; record actual file sizes and digests in a signed manifest before enabling. Reject missing graphs, unresolved LFS pointers or mismatched files. Include any referenced external tensor data.

```text
resources/caption/
  node.exe                         (node on macOS)
  caption.cjs
  worker.cjs
  node_modules/                    (locked production dependencies)
  models/077550ae0729f9af280c9d885ea9b0380fc8e815/Xenova/vit-gpt2-image-captioning/
    config.json
    preprocessor_config.json
    tokenizer.json
    tokenizer_config.json
    generation_config.json         (optional)
    onnx/encoder_model.onnx
    onnx/decoder_model_merged.onnx
```

3. The editor's trusted decoder must check ownership, format, encoded size and source pixel limits **before full decode**. Apply orientation, composite transparency and provide an immutable, tightly packed row-major sRGB preview (8-bit RGB, no padding, each side 1–1024). The main adapter copies only those bytes and dimensions. The worker constructs `RawImage`; the model processor applies configured resizing, rescaling and normalization to produce `pixel_values`. The pipeline uses the FP32 encoder and merged decoder with greedy generation capped at 32 new tokens. It batch-decodes with special tokens skipped. The worker trims the first `generated_text` and rejects empty or oversized output.
4. Each call cold-starts a child. Measure startup and peak memory with two simultaneous model copies before rollout. The worker disables remote models and caches, requests local files and CPU, disposes the pipeline before replying and exits on parent disconnect. Abort or a 60-second deadline requests termination; only child `close` settles the job. If termination fails, capacity stays occupied. Revoke grants on shutdown and opt-out. Test parent crashes separately: a blocked native call can delay disconnect handling. The process is trusted, **not a sandbox**. Enforce egress restrictions externally, exclude pixels and captions from telemetry, logs and crash uploads, and review dump retention. No remote retry.

Source checks: [3.8.1 package](https://github.com/huggingface/transformers.js/blob/3.8.1/package.json), [caption example and decoding](https://github.com/huggingface/transformers.js/blob/3.8.1/src/pipelines.js), [RawImage](https://github.com/huggingface/transformers.js/blob/3.8.1/src/utils/image.js), [processor](https://github.com/huggingface/transformers.js/blob/3.8.1/src/base/image_processors_utils.js), [graph selection](https://github.com/huggingface/transformers.js/blob/3.8.1/src/models.js), [offline loader](https://github.com/huggingface/transformers.js/blob/3.8.1/src/utils/hub.js), [Node fork and IPC](https://github.com/nodejs/node/blob/v26.15.1/doc/api/child_process.md), [Electron ASAR limits](https://www.electronjs.org/docs/latest/tutorial/asar-archives).

## Host wiring (illustrative, not run)

Use an existing trusted editor with a standard, secure, app-owned `app://editor` protocol serving only packaged content. Do not register arbitrary paths or remote content. The example fails closed unless the top frame reports exactly the expected origin and document URL. Check both in the pinned host; don't accept opaque origins. Configure the window with `sandbox: true`, `contextIsolation: true`, `nodeIntegration: false` and an absolute `preload` path in `webPreferences`. Restrict navigation, new windows, scripts and network destinations in the host.

Ship `host.cjs` and `service.cjs` with the base app. Call `startImages` once in the CommonJS main module. Disabled startup skips loading the optional adapter. A missing adapter leaves the handlers installed; authorized requests return `unavailable` without decoding. Missing worker resources fail at request time. Keep manual editing independent of this feature.

```js
const { ipcMain } = require('electron');
const { startImages } = require('./host.cjs');

// Trusted startup policy and the editor's existing bounded decoder.
const authorizeEditor = startImages(ipcMain, {
  optedIn,
  resourcesPath: process.resourcesPath,
  makePreview: (handle, signal) => editor.decodePreview(handle, signal)
});

// After the trusted document loads, before enabling caption requests:
const cleanup = authorizeEditor(win, new Map([['img1', 'asset_42_v3']]));
```

Call `cleanup()` immediately on opt-out, scope or account changes and shutdown. Repeated cleanup is safe. Recheck access before reauthorizing. Replacement, navigation, renderer loss and destruction revoke the old grant and release its handle budget. Opt-in is a startup snapshot; keep grants revoked after opt-out until an approved restart.

`editor.decodePreview` is a host integration point. Resolve the immutable asset version, recheck ownership and decode off the main thread only when called. Return `{ width, height, rgb }` with `rgb` a `Uint8Array` as specified above. Honor abort and enforce a decoder deadline: the 60-second worker timer starts after decoding. The two global slots cover both decoding and inference; a busy request never decodes. Avoid retaining previews in the editor's handle registry.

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

`allowedAssets` is a main-owned Map from opaque IDs to immutable string handles. Both use 1–64 ASCII letters, digits, `_` or `-`. The service snapshots at most 4,096 entries across all windows. Invalid entries or overflow deny the entire incoming grant; scope large collections to a smaller working set and reauthorize explicitly. Never derive a path from an ID. `describeLocal(handle, { signal, device })` receives the startup selection (`cpu` by default or `windows`) from main. Dispatch off the main thread, enforce local-only execution and return a nonblank caption of at most 500 UTF-16 units. Reject if assets are missing or invalid; failures become `unavailable`. No automatic download, upload, telemetry, remote fallback or mid-request provider switching. The adapter is trusted code, not sandboxed by this contract. Prefer a qualified existing cross-platform worker over another runtime; keep manual descriptions if none qualifies.

## Manual host checklist (all open)

- [ ] Record packaged build, Electron version, OS/architecture and adapter/model revisions and rights. Launch installed Windows and Mac builds separately; verify worker assets and no unconditional platform-specific imports.
- [ ] Check main-frame origin, isolation and preload exposure. Try a sibling window, child frame, unknown ID, reload, close and renderer loss. Confirm revocation and no cross-window result or cancellation.
- [ ] Validate handle ownership, file type, byte and decoded pixel limits before expensive processing. With approved synthetic fixtures, reject corrupt/oversize input and compare two text-free scenes with similar objects but different actions. Check subject/action accuracy, not just labels.
- [ ] Switch rapidly, cancel, saturate both slots and terminate a stuck worker. Check responsiveness, stale replies, slot recovery and preservation of edits.
- [ ] With authorization, trace attempted egress and repeat with networking denied on clean first use and cached restart. Check missing assets, refused provisioning, logs and crash reporting. Verify actual execution with request-correlated traces, not the CPU option alone.

Official docs consulted (2026-12-21, upstream not host-pinned): [Electron IPC](https://www.electronjs.org/docs/latest/tutorial/ipc), [sender validation](https://www.electronjs.org/docs/latest/tutorial/security), [WebContents](https://www.electronjs.org/docs/latest/api/web-contents), [WebPreferences](https://www.electronjs.org/docs/latest/api/structures/web-preferences), [Node test runner](https://nodejs.org/api/test.html), [strict assertions](https://nodejs.org/api/assert.html).
