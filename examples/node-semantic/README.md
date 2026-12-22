# Offline semantic search from CommonJS

From the checkout root, use PowerShell 7 and Node on PATH (tested with Node 26).
Start in a **Node host**, not an Electron renderer. Run the guards and lexical
searches on synthetic data first. This needs no model, SDK, restore or network:

```powershell
pwsh -NoProfile -File examples/node-semantic/test.ps1
```

## Verify and run the same MiniLM pack

For **local CPU inference** use Windows x64, x64 PowerShell, a private local
TEMP, SDK 11.0.101 and .NET runtime and reference pack 11.0.1 under Program Files.
The default NuGet cache must already contain the [pinned DLLs](../ort-runtime.ps1)
from Microsoft.Windows.AI.MachineLearning 2.5.96 and System.Numerics.Tensors 9.0.0.
Review the [manifest and terms](../pretrained/assets.json). Use an approved FP32
all-MiniLM-L6-v2 graph (`minilm.onnx`) and vocabulary (`vocab.txt`) together in
an existing absolute folder on a fixed local drive outside the checkout, without
links or cloud placeholders. Nothing is downloaded or installed.

Replace the example directory once. Verification can print the directory.
Run the second command only after verification succeeds and you approve execution:

```powershell
$pack = 'C:\Evaluation\search'
./winai models verify search -Directory $pack
pwsh -NoProfile -File examples/node-semantic/test.ps1 -RunLocal -Directory $pack
```

`-Directory` alone is refused. `-RunLocal` without `-Directory` still uses
`%TEMP%\windows-local-ai\models`. An explicit directory never falls back to it.
The launcher repeats the lexical checks, verifies originals and temporary copies,
then compiles the encoder and runs the fixtures. Expect exit 0 with `fixture 1 -> 1`
(a paraphrase lexical search misses) and `fixture 2 -> abstain` (whales).
`BLOCKED:` (exit 2) is not a lexical success. For a missing graph or vocabulary,
check the folder and filenames. For size or digest mismatch, stop and consult the
pack owner. For missing runtime DLLs or SDK, check the prerequisites above.
There is no remote fallback.

## Recheck access before showing a result

The [reader helper](reader.cjs) captures the permitted passages before dispatch. Just before rendering, pass fresh state from the trusted host. This example uses plain JSON data:

```js
const { beginCitation } = require('./reader.cjs');
const initial = { active: 'q1', account: 'A', index: 'v1', cancelled: false,
  allowed: { p: 'Schedule not approved.' } };
const display = beginCitation(initial);
const reply = { id: 'q1', index: 'v1', source: 'p', quote: 'approved' };
console.log(display(reply, initial)); // The whole passage retains “not”.
console.log(display(reply, { ...initial, allowed: {} })); // null after revocation
```

Generate a fresh request ID for each search, invalidate it on cancellation or account changes, and change the index revision after rebuilding. Never reuse an active ID. Bind the reply to its original request, never to whichever request is active when it arrives. Clear old output when access changes. Render only the returned passage as plain text; `null` means suppress the result. This checks evidence, not whether it answers the question. A snapshot accepts up to 256 passages of 4,096 UTF-16 units each. Discard the function after use. Real authorization and persistent storage belong to your host. The worker here ranks only fixed public fixtures.

You can recheck the same request while it is active. Discard the closure when it completes, is cancelled or changes account. A new request needs a new snapshot.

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

The ordinary lexical and MiniLM smoke queries now use the [JavaScript passage search library](../../docs/components.md) inside the worker. Each worker receives one request for a fixed public fixture, so its account and revision stay constant. The paired catalogue comparison still uses the original ranker. For an application with changing permissions, check current authorization again in the host before displaying any reply.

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
The encoder accepts exactly three strings (query and two passages, each at most 120 characters) in a JSON array shorter than 1,024 characters on stdin. Worker output is capped at 32,768 bytes. These fixture limits are independent of the display helper's 256-passage bound. The encoder waits for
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

## Copy into another project

In a monorepo preserve these relative paths, including case, or update the
worker import and PowerShell helper references together. Resolve from the module
and script directories, not the workspace's current directory. For a standalone
copy take `examples/node-semantic/`, `src/javascript/search.mjs` and `src/SearchAdapter/local-search.mjs` in the same layout;
for `-RunLocal` also take `examples/ort-runtime.ps1` and
`examples/pretrained/{assets.ps1,assets.json,Retrieval.cs}` from the same reviewed
revision. Preserve applicable licenses. No other example or UI project is needed.

The launcher reuses the pinned runtime helper and `Retrieval.Encoder` and
removes its temporary directory on normal exit.

The cosine floor **0.45** is illustrative, not a confidence probability. For a
new corpus label representative paraphrases, confusing near misses and no-answer
queries. Sweep the floor on a calibration split, compare false accepts and missed
hits against lexical search, then freeze and measure on separate held-out data.
Repeat after changing the encoder, preprocessing, chunking or corpus. These two
semantic probes are smoke checks, not accuracy evidence.
