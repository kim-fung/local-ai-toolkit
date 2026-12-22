# Single-file feature adapters

Copy **one** `Local<Name>.cs` into a .NET 8+ SDK project or `local-<name>.mjs` beside a Node ESM caller. Each file stands alone; there is no registration, package, model, endpoint, storage or background service. Copy only the matching import and call below. The values are synthetic; `42` is a byte fixture, not a decodable image.

```csharp
using WinAi.Integration;

var reply = await LocalChat.ReplyAsync("When?", manual: "Monday");
var summary = await LocalSummarize.SummarizeAsync("Agenda\nBudget\nLunch", maxLines: 2);
var citation = await LocalKnowledge.CiteAsync("budget", new[] { "Agenda", "Budget approved" });
var transcript = await LocalOcr.ReadAsync(new byte[] { 42 }, manual: "Total: 12");
var total = await LocalExtraction.ExtractAsync("Total: 12", "Total");
```

```js
import { reply } from './local-chat.mjs';
import { summarize } from './local-summarize.mjs';
import { cite } from './local-knowledge.mjs';
import { read } from './local-ocr.mjs';
import { extract } from './local-extraction.mjs';

const answer = await reply('When?', { manual: 'Monday' });
const summary = await summarize('Agenda\nBudget\nLunch', { maxLines: 2 });
const citation = await cite('budget', ['Agenda', 'Budget approved']);
const transcript = await read(Uint8Array.of(42), { manual: 'Total: 12' });
const total = await extract('Total: 12', 'Total');
```

## Provider contract

Pass an approved local async callback as `provider:` in C# or `provider` in the final JS options object. Remove `manual` when doing so. For example, to test dispatch with an in-memory echo:

```csharp
var echo = await LocalChat.ReplyAsync("Hi", provider: (prompt, token) => System.Threading.Tasks.Task.FromResult(prompt), cancellation: System.Threading.CancellationToken.None);
```

```js
const echo = await reply('Hi', { provider: async (prompt, signal) => prompt, signal: new AbortController().signal });
```

Each callback receives the inputs below followed by the caller's `CancellationToken` (`cancellation`) or optional `AbortSignal` (`signal`). Return a `Task<T>` or promise. Cancellation is cooperative: checked before dispatch and after completion; the provider must honor it during inference. Errors propagate without retry or switching modes. The host enforces locality, input permissions, resource limits and review before use.

| File pair | Without provider | Provider inputs before cancellation → awaited value |
|---|---|---|
| `LocalChat.cs` / `local-chat.mjs` | Require a nonblank manual reply. No history retained. | prompt → nonblank reply |
| `LocalSummarize.cs` / `local-summarize.mjs` | First `maxLines` nonblank lines (positive integer, default 3). This is an excerpt, not generated prose. | source, maxLines → nonblank summary within limit. Both modes trim lines, omit blanks and join with LF. |
| `LocalKnowledge.cs` / `local-knowledge.mjs` | First authorized passage containing all whitespace-separated query terms, ignoring case. | query, read-only passage snapshot → zero-based index or null. Returns `(Index, Quote)` / `{index, quote}` from the snapshot, or null for no evidence. Empty arrays skip dispatch. |
| `LocalOcr.cs` / `local-ocr.mjs` | Require a nonblank manual transcription. | nonempty `ReadOnlyMemory<byte>` / `Uint8Array` → nonblank transcript. Keep bytes stable. Host validates image format and size. |
| `LocalExtraction.cs` / `local-extraction.mjs` | Unique case-sensitive `label: value` line, trimmed; missing, blank or duplicate gives null. | source, trimmed single-line label without colon → exact nonblank substring or null. Presence does not prove the field is correct. |

Knowledge matching uses .NET ordinal ignore-case or Node lowercase with both Greek sigma forms mapped to `σ`. Thus `ΟΣ` matches inside `ΟΣΑ` without altering the returned quote. Neither path promises locale-aware search, Unicode normalization or full case folding. Casing and whitespace rules can differ by runtime; use a shared provider if exact multilingual parity is required.

Knowledge snapshots are copied before any asynchronous yield. Both adapters check cancellation during preprocessing and before provider dispatch. With a signal, Node also yields between batches of 256 passages during validation and matching so queued aborts can run. Cancellation cannot interrupt an individual string operation or atomically prevent a race after the last check; providers must check cancellation themselves.

## Synthetic verification

From the repository root run `pwsh -NoProfile -File tools/test-feature-adapters.ps1 -BuildFixtures` with Node 18+ and an installed SDK, .NET 8 targeting packs and runtime. Omit the switch for Node only. Tests stage each adapter alone and all five together in temporary directories. No model or real image inference is tested.
