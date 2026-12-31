# Search authorized passages in .NET and JavaScript

Use these source libraries when a search can finish after the reader has switched accounts, changed documents or lost access. Each returns the original passage ID and **full text** or no result. For example, searching for `approved` should preserve the word `not` in `The meeting date is not approved.` A keyword match alone cannot answer whether the meeting was approved.

## Choose what to copy

| Starting point | Compatibility | What travels with your code |
|---|---|---|
| [Standalone adapter](integration.md) for an existing app | SDK-style .NET 8+ (C# 12 for additional adapters) or Node 22+ ESM | One feature file in your language. Search returns an index or `null`; your app checks access and resolves the passage. |
| Source library for search and caption review | .NET 11 SDK or Node 22+ ESM | Copy `shared` plus `dotnet` **or** `javascript` from [inputs.json](../src/inputs.json). Keep repository-relative paths. Search returns a passage or `null`; caption review manages a preview, not a saved edit. |
| [Generated app](starters.md) for a new project | Console, WinUI or Electron; check the selected template's prerequisites | Keep the generated tree and its README together. The app is not a library reference. WinUI needs its reviewed local feed; a Node check does not launch Electron. |

Keep [LICENSE](../LICENSE) and [NOTICE.md](../NOTICE.md) with copies. Take all inputs from one revision, then repeat the checks when updating. There is no package to install. For JavaScript captions alone, `captions.mjs` has no imports; search needs both search files. For .NET, reference the whole project from a sibling directory so your app does not also compile its sources.

To test the source library handoff from the repository root, use PowerShell 7.4+ with both toolchains installed:

```powershell
pwsh -NoProfile -File tools/test-sdk-consumers.ps1
```

The check copies only the listed inputs into separate temporary trees and writes a new caller in each. It restores with cleared feeds, builds .NET without another restore and runs Node directly. Expect two `PASS` lines for search, errors and caption review. The callers use synthetic data and no model. Both trees are removed on exit.

## Run the two readers

From the repository root, choose either example. No model, server or package download is required. The combined check compares both programs with ten expected outcomes, including a revocation during encoding.

```powershell
node src/Reader/reader.mjs                       # Node 22+ only
pwsh -NoProfile -File src/test.ps1               # .NET 11 SDK only
pwsh -NoProfile -File src/test.ps1 -WithNode     # Both runtimes
```

Each reader prints these lines. The first parking hit uses keywords. The second uses a synthetic encoder. The next three suppress a revoked passage, an account switch and a superseded request. The last three show deliberately injected failures.

```text
meeting: The meeting date is not approved.
No result
parking: Charging is available in the garage.
parking: Charging is available in the garage.
No result
No result
No result
Cancelled
Provider failed
Invalid input
```

## Use it in an app

**.NET.** Reference [LocalPipeline.csproj](../src/LocalPipeline/LocalPipeline.csproj), as in [the reader project](../src/Reader/Reader.csproj). Keep `src/Directory.Build.props`, `src/NuGet.Config` and `src/SearchAdapter/LocalSearch.cs` in their relative locations. The project already compiles that adapter. If you previously copied the standalone adapter into your app, choose one integration to avoid duplicate definitions. Run synchronous search off your UI thread.

```csharp
using LocalPipeline;

var start = new SearchSnapshot("q1", "reader", "v1", [
    new Passage("meeting", "The meeting date is not approved.")
]);
var live = start;
var hit = PassageSearch.Find("approved", start, () => live);
Console.WriteLine(hit?.Text ?? "No result");
```

**Async semantic search in .NET.** Use `PassageSearch.FindSemanticAsync` with a `Func<string, CancellationToken, Task<float[]>>`. If your provider already matches that signature, pass it directly. To check a specific width, compile [LocalEmbeddings.cs](../src/MediaAdapters/LocalEmbeddings.cs) once in **your app**, not in `LocalPipeline`. For a sibling app under `src`, add `<Compile Include="../MediaAdapters/LocalEmbeddings.cs" />` inside an `ItemGroup`. The [external consumer check](../tools/test-sdk-consumers.ps1) exercises this arrangement with a synthetic provider.

Append this to the example above in a .NET 11 console app with implicit usings. The synthetic provider assigns the query and the meeting notice the same vector, so the result should be `The meeting date is not approved.` Replace the provider and width together for a real encoder.

```csharp
using var stop = new CancellationTokenSource();
const int dimensions = 2;
static async Task<float[]> Provider(string text, CancellationToken cancellation)
{
    await Task.Yield();
    cancellation.ThrowIfCancellationRequested();
    return text is "decision" or "The meeting date is not approved." ? [1, 0] : [0, 1];
}
async Task<float[]> Encode(string text, CancellationToken cancellation)
{
    var result = await Lait.Integration.LocalEmbeddings.EmbedAsync(
        text, dimensions, Provider, cancellation);
    return result.Value ?? throw new NotSupportedException();
}

var semanticHit = await PassageSearch.FindSemanticAsync(
    "decision", start, () => live, Encode, minimum: 0.9, cancellation: stop.Token);
Console.WriteLine(semanticHit?.Text ?? "No result");
```

For UI callers, start the search on the UI context and `await` it. The search preserves the caller's synchronization context, when present, for calls to `current` and `encode`. Keep both callbacks responsive. Don't block on `.Result` or `.Wait()`; the search may need that same context to continue.

**After awaiting, recheck immediately before display.** The active request, account, revision or access to the exact passage ID and text can change between the search's last check and your UI update. Read the current state again on the UI thread and clear the result if cancelled, stale or unauthorized. If you queue the update, perform this check inside the queued callback.

The async path awaits the trimmed query and each passage in order, with 1–8,192 components per vector. It checks live access before each call and again before returning a hit. The first best score wins ties. Choose a threshold for your encoder; `0.9` is illustrative. Missing support is not a keyword request. For an existing synchronous `double[]` encoder, keep using `Find`.

**JavaScript.** Import [search.mjs](../src/javascript/search.mjs) from an ES module, preserving the relative path to `src/SearchAdapter/local-search.mjs`. This example assumes the importing file is in the checkout root.

```js
import { search } from './src/javascript/search.mjs';

const start = { requestId: 'q1', account: 'reader', revision: 'v1',
  passages: [{ id: 'meeting', text: 'The meeting date is not approved.' }] };
let live = start;
const hit = await search('approved', start, () => live);
console.log(hit?.text ?? 'No result');
```

Replace `() => live` with a synchronous read of your **current authorized state**. Use a unique request ID, account ID and index revision. Invalidate the request on cancellation or permission changes. Never reuse an ID after switching away and back. Clear any existing result immediately. Before painting a queued result, recheck its request and permissions on the UI thread. Neither library authenticates users, watches state after return or grants access to a source.

Return a consistent snapshot on every read. In .NET, publish a new record and a new immutable or privately copied passage list together. For example, use the same `lock` for assigning `live` and returning it from `current()`. Never mutate the published list after releasing the lock. In JavaScript, do not pass an async function as `current`; a promise is rejected. Load permissions first, then expose the current version synchronously.

| Situation | Behavior |
|---|---|
| Blank query, empty list, no hit, stale state or revoked result | Returns `null`. Render no previous text. |
| Malformed initial data or duplicate IDs | Throws or rejects. IDs are case-sensitive, nonblank and at most 256 UTF-16 units. Up to 256 passages; text must be nonblank. Passage and query limit: 4,096 units each. |
| Keyword search | First original passage containing all terms, ignoring case. Reordering the live list does not change that choice. Text matching follows each runtime's own Unicode rules. |
| Semantic search | Supply an approved local encoder and finite cosine minimum from −1 to 1. In JavaScript pass `{ encode, minimum, signal }` as the options argument. `encode(text, signal)` returns a numeric vector or a promise for one. Use equal widths and finite values with nonzero norm. The original passages must remain authorized before each call. No automatic keyword retry. |
| Cancellation | Pass `cancellation:` in C# or `{ signal }` in JS. Handle `OperationCanceledException` or `AbortError`. Cancellation wins if an encoder fails after cancellation. An encoder that ignores cancellation may still finish. |
| Provider failure | Catch exceptions separately from a miss. Do not log raw provider errors or private passages. The .NET API propagates provider exceptions; JS reports a generic search error. |

The [.NET reader](../src/Reader/Program.cs) and [Node reader](../src/Reader/reader.mjs) show how to pass a local encoder. For a real encoder with separately staged assets, see [the MiniLM worker](../examples/node-semantic/README.md). Keep one encoder revision for the query and all passages. The snapshots are intended for small lists; repeated permission checks and per-request encoding are not a persistent index.

## Review a caption without saving it

Run `pwsh -NoProfile -File src/test.ps1 -WithNode` to exercise both caption callers along with the readers. The [.NET desk](../src/CaptionDesk/Program.cs) demonstrates a delayed reply, manual preview and revoked access. See the archived [two-window JavaScript example](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/electron-image-service/review.mjs) with in-memory IPC. Neither needs an image or a live model.

| Host | How to connect it |
|---|---|
| [.NET](../src/LocalPipeline/CaptionReview.cs) | Assign a unique `CaptionRequest` to each selection, even for the same photo. Call `CaptionReview.SuggestAsync` with a thread-safe state accessor and an approved local provider. Clear the previous preview and cancel its token when the user switches. Check `CanDisplay` on the UI thread immediately before showing the result. Ignore `null` and stale callbacks without clearing a newer preview. |
| [JavaScript](../src/javascript/captions.mjs) | Create a session per window with `createCaptionSession({ current, describe, publish })`. Keep state reads and preview updates synchronous. Use `request(selection)` for fresh intent, `cancel()` on invalidation and `dispose()` on close. The host owns the grant and resolves the item ID. |

Both hosts accept at most 500 UTF-16 units before trimming edge whitespace, including U+0085 and U+FEFF. Blank text is rejected. The .NET provider receives the full immutable request. Resolve its exact account, photo and revision, never a mutable current selection. Pass a per-request cancellation token so `CanDisplay` can reject a queued preview even after the call finishes.

A suggestion is never a saved edit. Map only **known absence** to `CaptionStatus.Unavailable` (no text) or `{ status: 'unavailable' }`. A refused, malformed, failed or partial response leaves the preview blank. Never infer absence from a thrown exception. For a manual suggestion, use the currently permitted text and label it as manual. Clear any existing display when access changes. See the [fallback table](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/docs/tutorials/06-captions.md#decide-what-to-show-when-a-suggestion-fails).

The .NET call waits for provider settlement and reports cancellation with `OperationCanceledException`. A JavaScript request can settle before its aborted worker exits. In both cases the host must bound concurrent work, enforce deadlines, and manage native resources separately. A cancellation request does not prove worker termination.

### Connect a JavaScript caption provider

From a root-level ES module, try this synthetic caller. It prints `shown generated A clock` followed by `blank null` after access changes. The preview lives only in memory.

```js
import { createCaptionSession } from './src/javascript/captions.mjs';

const photo = { account: 'reader', item: 'clock_1', revision: 'v1' };
let live = { ...photo, allowed: true, manual: 'Round clock' };
let preview = null;
const session = createCaptionSession({
  current: () => live,
  describe: async (selection, { signal }) => {
    signal.throwIfAborted();
    return { status: 'ok', caption: 'A clock' };
  },
  publish: value => { preview = value; }
});
const status = await session.request(photo);
console.log(status, preview.source, preview.caption);
live = { ...live, allowed: false };
session.cancel();
console.log(await session.request(photo), preview);
session.dispose();
```

Use an opaque `item` (1–64 ASCII letters, digits, `_` or `-`) and exact, nonblank `account` and `revision` strings up to 256 UTF-16 units. `describe` receives the frozen selection plus `{ token, signal }`. Return exactly `{ status: 'ok', caption }` for a complete suggestion or `{ status: 'unavailable' }` for a known missing capability. `publish` receives `null` to clear or `{ token, source, caption }` to display, with source `manual` or `generated`. Keep the token local and render only from this synchronous callback. The request promise reports `shown`, `blank` or `cancelled`; it does not carry the caption. See the [service integration](https://github.com/kim-fung/local-ai-toolkit/blob/v1.0.0-beta.6/examples/electron-image-service/README.md#run-a-suggestion-review-without-electron) for cancellation and worker error mapping.

## Ranking and evidence checks

The .NET check builds the library, four console apps and a check runner separately in Release mode. Restore sources are cleared. Build output stays under `src/`.

- [Rank](../src/Rank/Program.cs) searches synthetic notices for `Lake fee`. Expect `managed-lexical: A,C,B`: both terms, subject alone, then field alone.
- [Verify](../src/Verify/Program.cs) retrieves a citation for `Lake access`. It prints `Abstain` for `Allowed`, then `A: Not allowed` for the exact supported answer. A retrieved ID alone does not establish support.
- [Checks](../src/Checks/Program.cs) exercises the same public API with scripted sessions, including explicit fallback, corrupt bytes, late output, a blocked stream and conflicting evidence. The script also compares both apps' complete output to their expected lines.

## Replace a provider

1. Supply a trusted `ModelId` (name, revision and uppercase SHA-256) independently of the artifact being checked. Create a [Route](../src/LocalPipeline/Pipeline.cs) with a runtime label, known local destination, qualified language, matching identity, artifact bytes and a factory. Unknown or remote routes are not eligible. This is caller-provided policy, **not** runtime discovery or a sandbox.
2. Open a fresh `ISession` from the verified byte snapshot. Do not reopen a file by name. The pipeline owns disposal, including on exceptions, and disposes the first session before opening a backup. The factory owns cleanup if construction fails. This copy-in-memory design is for small artifacts.
3. Deliver ordered deltas serially, propagate callback errors, honor the token and join all work before returning. Buffer drafts until `Complete`. A blank success becomes `Incomplete`. Caller cancellation throws `OperationCanceledException`; expiry throws `TimeoutException`. One cooperative deadline covers both attempts. It cannot forcibly interrupt blocking native code or cleanup.
4. Pass `fallback:` only for an explicitly approved alternative. Only `UnavailableBeforeEffects` with **no** publication permits one retry. Even an empty delta commits the attempt. Never report that status after a possible side effect. Exceptions are not retry signals. `Result` identifies the selected route and requested model; check status before claiming execution or success.

## What this proves

[NoticeSearch](../src/LocalPipeline/Notices.cs) is a portable managed lexical scorer. Its two pinned bytes weight subject and field term matches 3:1. It streams matching IDs in descending score order with ordinal ID tie-breaking. It is not a neural model, embedding index or hardware benchmark.

`Evidence.Supports` expects canonical structured strings, not prose. Supply the **full current snapshot** used for retrieval, not just top hits. It requires exact subject, field, value and citation, rejects blank fields and duplicate IDs, and abstains on contradictory values for that subject and field. It does not authenticate sources or infer synonyms. Keep the snapshot stable for the request and validate source provenance separately.
