# Foundry Local adapter

[LocalFoundry.cs](LocalFoundry.cs) gives a .NET app working summaries, chat and document answers from one file. It needs .NET 8 or later, C# 12 and `Microsoft.AI.Foundry.Local` 2.5.0.

Start a new app with `./lait new summarize`, or preview adding the file to an app you have:

```powershell
./lait add summarize --project PATH --integrate --provider foundry --plan
```

Apply it with the Plan ID it shows, then add the package yourself with `dotnet add package Microsoft.AI.Foundry.Local --version 2.5.0`. Keep `--provider foundry` when you undo. `chat` and `knowledge` add the same file.

```csharp
using Lait.Integration;

await using var local = await LocalFoundry.StartAsync("MyApp", cancellation: token);
var model = await local.FindAsync("qwen3.5-2b-text-generic-cpu:1", token);
// Show model.SizeMb and model.License, and get a clear yes, before DownloadAsync.
if (model is not { Downloaded: true }) return;
await local.LoadAsync(model.Id, token);

var summaries = await local.SummarizeAsync(note, token);   // null: no complete summary
if (summaries is null) return;
var check = SummaryCheck.Compare(note, string.Join("\n", summaries)); // show these beside the summary
var answer = await local.AskAsync("When?", passages, token); // null: no supported answer
var reply = await local.ReplyAsync("Hello", token);        // null: cut off
```

- `CatalogAsync` lists chat models to choose from. `ListHardware` shows GPU and NPU support for this PC.
- `UseHardwareAsync` sets one up. It can download files, so ask first. Call it each time your app starts, before you look up a GPU or NPU model. It has worked with one [Snapdragon NPU](../../templates/foundry/README.md#on-a-snapdragon-pc).
- `SummaryCheck` is a separate file: copy [SummaryCheck.cs](../SummaryCheck/SummaryCheck.cs) too. It lists sentences that seem changed, new numbers and dates, and every other sentence with a condition or a negative. It is English only, and it misses swapped names.
- Pass only passages the current reader may see.
- Handle one request at a time, away from the UI thread, and offer a way to cancel.
- Keep your app useful without a model.
- Null is a normal result. Say that there is no answer rather than guessing.