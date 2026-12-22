# Media adapters

Copy just the `Local…cs` file for your operation into a .NET 8+ project, or its `local-….mjs` counterpart beside your Node ESM caller. No package, shared helper, model, device or service is required. A missing provider means **unsupported**, not an empty prediction. The examples below use synthetic callbacks to show the contract, not inference.

## C#

```csharp
using System;
using System.Threading;
using System.Threading.Tasks;
using WinAi.Integration;

using var request = new CancellationTokenSource();
var token = request.Token;
ReadOnlyMemory<byte> image = new byte[] { 1 };
ReadOnlyMemory<byte> audio = new byte[] { 2 };
var tag = await LocalClassification.ClassifyAsync(image,
    (bytes, ct) => Task.FromResult(new LocalClassification.Prediction("circle", 0.9)), token);
var description = await LocalCaption.CaptionAsync(image,
    (bytes, ct) => Task.FromResult("A circle"), token);
var transcript = await LocalTranscription.TranscribeAsync(audio,
    (bytes, ct) => Task.FromResult("Hello"), token);
var embedding = await LocalEmbeddings.EmbedAsync("circle", 2,
    (text, ct) => Task.FromResult(new float[] { 1, -2 }), token);
var missing = await LocalCaption.CaptionAsync(image); // Supported == false, Value == null
if (tag.Supported) Console.WriteLine(tag.Value!.Label);
```

## Node ESM

```js
import { classify } from './local-classification.mjs';
import { caption } from './local-caption.mjs';
import { transcribe } from './local-transcription.mjs';
import { embed } from './local-embeddings.mjs';

const request = new AbortController();
const { signal } = request;
const image = new Uint8Array([1]);
const audio = new Uint8Array([2]);
const tag = await classify(image, { signal, provider: async (bytes, s) => ({ label: 'circle', score: 0.9 }) });
const description = await caption(image, { signal, provider: async (bytes, s) => 'A circle' });
const transcript = await transcribe(audio, { signal, provider: async (bytes, s) => 'Hello' });
const embedding = await embed('circle', 2, { signal, provider: async (text, s) => [1, -2] });
const missing = await caption(image); // { supported: false, value: null }
if (tag.supported) console.log(tag.value.label);
```

## Contract and limits

| Operation | Input | Successful value |
| --- | --- | --- |
| Classification | One encoded image, 1–8,388,608 bytes | One nonblank label up to 128 UTF-16 units and a finite score in [0, 1], not necessarily calibrated |
| Caption | Same image limits | Nonblank description up to 2,048 UTF-16 units |
| Transcription | One audio clip, 1–16,777,216 bytes | Nonblank transcript up to 32,768 UTF-16 units; silence needs a separate host policy |
| Embeddings | Nonblank text up to 8,192 UTF-16 units and expected dimension 1–8,192 | Independent `float[]` or `Float32Array` of that exact length with finite components. Node also accepts a provider number array and rounds to float32. No normalization or model compatibility check. |

Input checks precede the unsupported result. Invalid input or output throws/rejects; provider failures propagate without retry or fallback. Keep input bytes stable until completion. The adapter forwards cancellation and checks before calling and after awaiting, so a late success after cancellation is discarded. It cannot stop an uncooperative provider or prevent stale display after return; the host owns timeouts and request identity.

Inject only trusted, approved local providers. The adapters do not enforce locality, decode bytes, limit decoded size or duration, sanitize output for display, or verify accuracy. The host owns consent, format checks, preprocessing, vocabulary, model selection, resource limits and review of results.

## Synthetic checks

From the repository root with PowerShell 7 and Node:

```powershell
pwsh -NoProfile -File tools/test-media-adapters.ps1
pwsh -NoProfile -File tools/test-media-adapters.ps1 -BuildFixtures
```

The first runs Node only. The second also requires the local .NET 11 SDK and runtime. It builds with C# 12, nullable checks, XML documentation and warnings as errors, using the repository's cleared NuGet sources. Both exercise each file alone and all four together in disposable copies. Fixtures stay `.txt` in the tree. Checks cover missing providers, forwarded inputs, bounds, malformed results, errors, cancellation before and during calls, and vector copying. They do not test real media or model quality.
