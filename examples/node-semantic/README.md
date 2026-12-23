# Offline semantic search from CommonJS

**Featured example.** See [all examples](../README.md).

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
./lait models verify search -Directory $pack
pwsh -NoProfile -File examples/node-semantic/test.ps1 -RunLocal -Directory $pack
```

`-Directory` alone is refused. `-RunLocal` without `-Directory` still uses
`%TEMP%\local-ai-toolkit\models`. An explicit directory never falls back to it.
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

## Search first, confirm a selected field separately

Use [review](review.cjs) in the trusted host with a hybrid catalogue service.
Show a `candidate` as the entire original passage, **not an answer**. Only on
a separate user choice ask for a reviewed field on that source. For example:

```js
const { review } = require('./review.cjs');
function searchFloor(service, readLiveState, invalidate) {
  const initial = readLiveState();
  const request = initial.active;
  // Fixture 0: Which floor has the electric car chargers?
  return {
    result: review(service, 0, initial).then(present => ({
      candidate: () => present(readLiveState()),
      onSelection: choice => present(readLiveState(), choice)
    })),
    cancel() {
      if (readLiveState().active !== request) return; // don't cancel a replacement
      invalidate(request); // synchronously clear the live ID and mark cancelled
      service.cancel();
    }
  };
}
```

Create `service` once per host search stream with `createIntentCandidates(session)`
from `search.cjs` using the verified staging session. Assign a fresh active ID
before each `const job = searchFloor(service, readLiveState, invalidate)`.
Call `job.cancel()` even while `job.result` is pending. After `await job.result`,
the same cancellation invalidates both display callbacks. Clear any old output.

`readLiveState()` supplies the reader state above with authorized catalogue
keys mapped to exact `records` strings (including the key prefix). Keep these
callbacks in the host. Recheck immediately before display, never cache the
returned data.

The JSDoc `FieldChoice` is `{source:'EV-105', field:'location'}` or
`{source:'PR-104', field:'instructions'}`. Never default a choice from the
top hit. `confirmed-field` includes source, revision, passage, field, verbatim
quote and zero-based UTF-16 `start` within the passage. Highlight in context.
Missing selection stays candidate-only; unsupported or mismatched selections,
no match or failed live checks abstain. Suppress output on `cancelled` or
`unavailable` too. Only fixed public records are ranked here; for private
data restrict the ranking corpus **before** dispatch as well.

**Explicit intent is additional information.** Selecting location confirms
what the record says about location, even if the original question asked
about price. It does not establish relevance, real-world truth or an answer
to that question. A choice cannot recover a missed record.

The separate [16 fixtures](intent-cases.cjs) exercise this distinction. With
scripted indices and again on local FP32 CPU MiniLM, all six paraphrases had
the right candidate, zero matched the unchanged grammar and six returned the
reviewed field with the correct supplied choice. CPU ranking also surfaced a
passage for the overnight price question, but no price. Neither run confirmed
any of the other ten cases (ambiguous, unsupported, no match, revoked,
cancelled or stale). The ambiguous cases supplied **no choice** and the
unsupported cases requested **price or toner**. These outcomes depend on the
supplied choice, not automatic rejection of ambiguous or unsupported queries.
Four controls change host state after a hit; one reuses
a historical bare key. These are small authored examples, not blind evaluation,
user-choice measurements or improved free-text accuracy. The scripted run
tests presentation, not retrieval quality.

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

## Opt in to conservative question lookup

Use `groundedLookup` **after** hybrid ranking when you want to show only a
reviewed location or set of instructions. In the trusted staged host, keep the
same question, request and authorized snapshot throughout. For example:

```js
const { createCatalogue, questions, groundedLookup } = require('./search.cjs');
const { beginCitation } = require('./reader.cjs');
// Create once per caller with the verified session, not a renderer-supplied path.
const catalogue = createCatalogue(session);
async function lookup(id, initial, readLive) {
  const display = beginCitation(initial);
  const { active, index } = initial;
  const candidate = await catalogue.search(id);
  const result = groundedLookup(questions[id], candidate);
  if (result.status !== 'hit') return result; // abstain, unavailable or cancelled
  const evidence = display({ id: active, index, source: result.source, quote: result.quote }, readLive());
  return evidence ? { status: 'hit', ...evidence } : { status: 'cancelled' };
}
```

Use the original catalogue keys (`EV-105`, `PR-104`) and full `records` strings
in the host's authorized `allowed` map, not array positions. Fixture 0 can show
EV-105; fixture 9 returns `{ status: 'abstain' }` even when ranking selects it.
Suppress cancelled results and clear stale output. This example ranks public
fixtures only; filter private data **before** ranking as well as before display.

The filter accepts a small grammar of whole English questions, an optional
matching `KEY. ` prefix and a matching reviewed field in the top record. It
doesn't infer entailment, switch sources, accept bare keys or fill missing facts.
It can reject a valid paraphrase. For example, “Where are the charging stations?”
can return a location, while “What is the location of the electric vehicle
charging points?” falls outside the grammar. Prefer `citedField` for explicit
form choices. Keep ranked passages separate from confirmed facts in free-text search.
Neither filter changes `createCatalogue` or `createSearch`.

The model-free command tests this policy with simulated candidates. `-RunLocal`
also runs [two frozen sets](lookup-cases.cjs) after the ten historical pairs.
`createCandidates(session).search(id)` ranks `lookupQuestions[id]` (0–19);
`check.cjs` compares each hybrid candidate with its filtered result. On the
cached FP32 CPU run, **each** ten-question set had the following counts:

| Policy | Correct hits | Missed positives | False accepts | Correct abstentions | Wrong IDs |
| --- | ---: | ---: | ---: | ---: | ---: |
| Hybrid | 4 | 0 | 3 | 3 | 0 |
| Grounded | 3 | 1 | 0 | 6 | 0 |

Both sets include unrelated, negative, unsupported-field and key-mismatch
questions. The filter missed the charger deck and stuck sheet paraphrases
(row 8 in each set). Both remain labelled as positives. All six observed
grounded hits fit two narrow question templates: where to charge an electric
car and how to clear a printer jam. These hand-written examples on two records
do not establish general paraphrase recognition or accuracy on other sources.

The original acceptance minimum was two correct hits per set. After observing
three, the regression checks require at least three per set, both source IDs,
no false accepts and no wrong IDs. Simulated and local runs check each hit's
field, exact quote and zero-based offset against independent expectations and
the original record, including its key prefix.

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
