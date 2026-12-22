# Offline semantic search from CommonJS

Start in a **Node host**, not an Electron renderer. This is a synthetic first-use
example, not a file indexer, a packaged Electron app or a model installer.
From the checkout root, with PowerShell 7 and Node on PATH (tested with Node 26):

```powershell
pwsh -NoProfile -File examples/node-semantic/test.ps1
pwsh -NoProfile -File examples/node-semantic/test.ps1 -RunLocal
```

The first command only runs guards and real lexical searches. No model, SDK,
package restore or network is needed. The second repeats those checks and opts
into **local CPU inference**. It must print both `fixture 1 -> 1` (a paraphrase
that lexical search misses) and `fixture 2 -> abstain` (whales). A missing pack
is a blocked run, not a lexical success. There is no remote fallback.

## Compare catalogue lookup with semantic search

`-RunLocal` also prints ten paired results and elapsed milliseconds. In the
trusted staged host, `createCatalogue(session)` from `search.cjs` selects
hybrid lookup; `createCatalogue(session, 'semantic')` selects the baseline.
Both accept only integer fixture IDs 0–9 via `search(id)` and share `cancel()`.
These are separate from the original `createSearch` fixtures below.

For example, fixture 2 (`pr-104?`) selects printer record **0** by key.
Fixture 7 asks about charging under the printer key. Hybrid strips the key
and checks the remaining topic against **only** the printer record. It returns
`null` rather than switching to parking. A key is a whole word of ASCII letters,
a hyphen and digits, matched case-insensitively against uppercase record keys.
Missing or ambiguous key matches and multiple keys refuse without inference;
a unique key alone also needs no encoder. No key means ordinary semantic search.
This is not a general identifier parser or an answer generator. Both methods
can retrieve a location for a price question. The last row reports that risk
and tests parity, not correctness. See `check.cjs` for labels and assertions.

## Show a cited field or decline

When the application knows the requested field from a form, keep that choice separate from ranking. For example, in the same trusted Node host:

```js
const { createCatalogue, citedField } = require('./search.cjs');
async function showPrice(session) {
  const catalogue = createCatalogue(session); // verified local staging session
  const hit = await catalogue.search(9);
  if (hit.status !== 'ok') return 'Search did not complete.';
  return citedField(hit, 'price')?.quote ?? 'No price in this source.';
}
```

Fixture 0 supplies a location quote with record key and source offset. Fixture 1 supplies printer instructions. Fixture 9 has no approved price, so the host declines even when ranking returns a location. The field is an explicit input. This does not infer intent from free text. For a changing corpus, bind reviewed fields to the authorized record and snapshot revision, recheck access at display time and discard stale replies. Never treat a model score as evidence that a particular field is present.

## What crosses the boundary

```js
// In a CommonJS Node host beside search.cjs, inside an async function:
const { createSearch } = require('./search.cjs');
const lexical = createSearch();
const result = await lexical.search(0); // { status: 'ok', mode: 'lexical', index: 1 }
```

For `createSearch`, only integers 0 (literal), 1 (paraphrase) and 2 (unrelated) select built-in
queries. Index 0 is the printer, 1 is parking, and `null` means no accepted
match. Never test the index for truthiness. `check.cjs` shows the semantic
equivalent: the trusted launcher supplies the staging session once, not the
caller. No file picker, user paths, URLs, free text or model options are accepted
by `search`. Treat the helper scripts and staging directory as private host code,
not public commands or a sandbox. Use a trusted, user-private local TEMP.

`search.cjs` forks `worker.cjs` per request. The CommonJS worker uses
`await import('../../src/SearchAdapter/local-search.mjs')` to load the named
ESM export `find`. For a native ESM worker, use `import { find } from
'../../src/SearchAdapter/local-search.mjs'` instead. Keep the explicit extensions;
no root `package.json` change, transpiler or npm dependency is required.
The encoder receives one JSON array (query and two passages) on stdin, then
EOF. The worker checks exit status, response size and three finite 384-wide
vectors before ranking. Only a small result goes back, never vectors or stderr.
This deliberately pays process and model startup per search, not a latency target.

`cancel()` asks the worker to abort and terminate its direct encoder child.
Replacing a search invalidates its ticket even if a late success arrives.
Cancellation returns `cancelled`; encoder or worker failure returns `unavailable`.
Offer a separately labelled lexical retry only on explicit choice. Don't retry
cancellation or convert a below-threshold result into a hit. Guards simulate a
late reply and a failure, and cancel a real Node job. They do not certify native
crash containment. The encoder has a 20 s timer; the host asks the worker to stop
at 30 s. For production, bound concurrent jobs and use OS process-tree supervision
for hangs and abrupt host shutdown.

## Electron integration (guidance, not an Electron test)

- Use a sandboxed, context-isolated renderer with Node integration off. In preload
  expose only `search(fixtureId)` and `cancel()` on fixed channels; never expose
  raw IPC, an executable, session, module name or path.
- In main, on **both** channels require the expected window's live `webContents`,
  `event.senderFrame === window.webContents.mainFrame`, and that frame's exact
  trusted app URL (for example `app://local/search.html`). Reject missing frames,
  subframes, redirects, extra arguments and invalid IDs. Deny unexpected navigation
  and new windows. Rate-limit before dispatch. Own one service per window; cancel
  on navigation or destruction. Check frame identity, authorization and request
  generation again before delivering results. Ignore stale replies in the view too.
- Put this Node host behind main's validated handlers in a dedicated, approved
  Node process. Don't assume the Electron executable is a standalone Node binary.
  Ship reviewed scripts and native runtime outside the renderer bundle and ASAR;
  keep process startup and environment under host control.

## Copy and offline prerequisites

In a monorepo preserve these relative paths, including case, or update the
worker import and PowerShell helper references together. Resolve from the module
and script directories, not the workspace's current directory. For a standalone
copy take `examples/node-semantic/` and `src/SearchAdapter/local-search.mjs`;
for `-RunLocal` also take `examples/ort-runtime.ps1` and
`examples/pretrained/{assets.ps1,assets.json,Retrieval.cs}` from the same reviewed
revision. Preserve applicable licenses. No other example or UI project is needed.

Local mode requires Windows x64, x64 PowerShell, SDK 11.0.101 and .NET 11.0.1
under Program Files, the existing default NuGet cache pins from `ort-runtime.ps1`
(Microsoft.Windows.AI.MachineLearning 2.5.96 and System.Numerics.Tensors 9.0.0),
and approved FP32 all-MiniLM-L6-v2 `minilm.onnx` and `vocab.txt` already in
`%TEMP%\windows-local-ai\models`. Review the manifest terms before use.
The launcher verifies originals and temporary copies, reuses the pinned runtime
helper and `Retrieval.Encoder`, and removes its temporary directory on normal exit.

The cosine floor **0.45** is illustrative, not a confidence probability. For a
new corpus label representative paraphrases, confusing near misses and no-answer
queries. Sweep the floor on a calibration split, compare false accepts and missed
hits against lexical search, then freeze and measure on separate held-out data.
Repeat after changing the encoder, preprocessing, chunking or corpus. These two
semantic probes are smoke checks, not accuracy evidence.
