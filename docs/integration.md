# Add a local feature to an existing app

Start in a trusted checkout with PowerShell 7.4 or newer. Choose one private project on a fixed local drive **outside the toolkit directory**. If the toolkit is `C:\work\local-ai-toolkit`, put Reader at `C:\work\Reader`, not under the toolkit. Use a clean branch, pause writers and avoid synced folders, links or remote mounts. Replace the example path before running it.

## 1. Inspect only what you approve

For an existing sibling you can use `$app = (Resolve-Path -LiteralPath '..\Reader').Path`. Supply that full path to the CLI. A preview without inspection can describe a project without resolving it, but inspection and edits refuse literal `..` segments.

```powershell
$app = 'C:\work\Reader'
./lait analyze --project $app
./lait plan search --project $app
```

Both commands above leave the project untouched and unread. `analyze --inspect-markers` checks just five expected root paths for metadata. The following broader opt-in lists up to 513 root names and reads a single root `package.json` or `.csproj` (UTF-8, at most 512 KiB). Keep output private: the plan identifies the target path. The tool does not traverse source folders, load package scripts, evaluate MSBuild, resolve imports, call a service or upload any data.

```powershell
./lait analyze --project $app --inspect-project
./lait plan search --project $app --inspect-project
```

Read the report for framework, target, architecture, packaging, known dependency names and likely entry points. Static manifest hints cannot identify the runtime actually used by a deployed feature. Verify that call separately. Use `--json` with analysis or preview for a `lait-preview-1` record. Treat `messages` and the plan ID as local project information; do not forward them automatically.

Choose one capability. Replace `search` consistently in all plan, apply and removal commands. `vision` and `speech` are broad advice-only goals. Without `--integrate`, `add` still creates a [separate companion](starters.md) for supported starter types.

| Capability | Adapter behavior and caller requirements |
|---|---|
| `search` | Keyword lookup or caller-supplied embeddings. Follow the example below. |
| `chat`, `summarize`, `knowledge`, `ocr`, `extraction` | [Text and document adapters](../src/FeatureAdapters/README.md). Choose a deterministic/manual route or explicitly supply an approved local callback. Verify output before publication. |
| `summarize`, `chat`, `knowledge` with `--provider foundry` | [A working Foundry Local adapter](../src/FoundryAdapter/README.md) for .NET. You add the package yourself, and keep `--provider foundry` in the undo commands. |
| `classification`, `caption`, `transcription`, `embeddings` | [Media and vector adapters](../src/MediaAdapters/README.md). Provide a local implementation and verify the model contract. Missing capability must stay visible. |

## 2. Review and apply one source addition

`plan search --inspect-project` explains the route. `add search --integrate --plan` previews the specific file change. Both can report the same create ID for an unchanged eligible app. Neither applies it. Removal has its own ID and requires `--undo` on both commands.

For Node and Electron choose a non-workspace package root. In a monorepo select one leaf package first and review inherited workspace scripts. If its manifest declares workspaces, copy the reviewed module into a disposable project and wire it manually. For C#, choose an SDK-style .NET 8+ project with ordinary default compilation and a single supported target. Custom imports, compile items and exclusions require manual review, except the starter's `.local` exclusion. Use C# 12 or newer for the additional adapters. Review inherited build properties separately. The CLI cannot attest that a new source file will be included in the evaluated build.

```powershell
./lait add search --project $app --integrate --plan
```

`--integrate --plan` authorizes the same manifest inspection and a check for an existing `LaitSearch` directory. Review the exact target, source hash and [C# adapter](../src/SearchAdapter/LocalSearch.cs) or [JavaScript module](../src/SearchAdapter/local-search.mjs). Only after review, paste the displayed ID in a separate invocation:

```powershell
$id = Read-Host 'Reviewed create plan ID'
./lait add search --project $app --integrate --apply --expected-plan $id
```

The plan binds operation, canonical path, manifest name and digest, adapter name and bytes, and any recovery destination. It is a consistency check, not a signature or an approval service. A changed manifest, existing directory or incorrect ID stops creation. The tool adds one file through a staged directory rename. No package, model, installer change or automatic call-site rewrite. The CLI never executes project build targets just because a manifest was inspected or an edit was approved.

## 3. Connect the existing search action

**Using chat instead?** Replace `search` with `chat` throughout, including undo. From an ES module in the Node project root, `import { reply } from './LaitChat/local-chat.mjs'` and try `await reply('Status?', { manual: 'Check the queue.' })`. This uses an explicit manual response. For server sessions and cancellation see the [local queue example](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/local-chat/README.md).

Use a stable list of passages the current reader may access. The return value is a zero-based index; zero is a valid answer. Null means no match. Show the passage as evidence, check permissions again before display and keep exact lookup available.

```csharp
string[] allowed = { "West wing", "East stairs" };
int? hit = Lait.Integration.LocalSearch.Find("stairs east", allowed);
// Expected: 1. Bind allowed[hit.Value] only when hit.HasValue.
```

```js
import { find } from './LaitSearch/local-search.mjs';
const allowed = ['West wing', 'East stairs'];
const hit = await find('stairs east', allowed); // 1
const controller = new AbortController();
controller.abort();
try {
  await find('stairs east', allowed, { signal: controller.signal });
  throw new Error('Expected cancellation');
} catch (error) {
  if (error.name !== 'AbortError') throw error;
}
```

CommonJS callers can use `const { find } = await import('./LaitSearch/local-search.mjs')` inside an async function. In Electron the main process should verify the sending frame and authorize passages before submitting a bounded request to an isolated worker. Keep raw document access, model paths and generic IPC out of the renderer. See the [Node semantic bridge](../examples/node-semantic/README.md) for a separate MiniLM exercise. Start with keyword lookup and compare the additional worker's accuracy, memory and latency before turning it on.

The default requires every whitespace-separated term as a case-insensitive substring. For semantic matching, pass one approved local encoder for the entire request and a calibrated inclusive cosine threshold. Use `Find(query, allowed, encode, minimum, cancellation)` with a `double[]` encoder or `await find(query, allowed, {encode, minimum, signal})` with an array, Float32Array or Float64Array encoder. Never mix revisions. Invalid vectors and inconsistent widths fail. Scores within `1e-12` tie; the earliest passage wins. Cancel between calls and suppress late UI updates; a token alone cannot stop blocking native code. Run costly work off the UI thread. This small-snapshot adapter re-encodes each passage per request; benchmark before considering it for larger corpora.

Build your reviewed app and check the original flow, a known positive, a no-answer case, cancellation, access revocation, missing assets and a disconnected restart. Require zero newly wrong critical answers, no unapproved transfer, and an agreed latency and memory budget. See [target checks](target-qualification.md). The [disposable rehearsal](../tools/test-integration.ps1) builds before, during and after the change; its callers already contain a gated import. It cannot validate an arbitrary application.

## 4. Restore the previous behavior

On a failed gate, disable the new action and remove your caller changes first. Preserve the prior implementation. Review a distinct removal plan and its sibling backup path:

```powershell
./lait add search --project $app --integrate --undo --plan
$undo = Read-Host 'Reviewed removal plan ID'
./lait add search --project $app --integrate --undo --apply --expected-plan $undo
```

Starting with `0.33.0-preview.2`, each copyable C# and JavaScript adapter includes the full [MIT license](../LICENSE) in a leading comment. Preserve that notice with copies or substantial portions. See [NOTICE.md](../NOTICE.md) for scope.

Automatic removal requires a single unchanged adapter. For an exact `0.33.0-preview.1` copy without the license comment, request a fresh removal plan **before** editing or replacing the file. Review the installed file's hash and backup path. If the copy is not recognized, reconcile it manually; do not strip comments or discard changes to force a match. Keep the backup until the original search passes offline after restart. Use a fresh removal plan after each reinstall.
