using Microsoft.AI.Foundry.Local;
using Microsoft.Extensions.Logging.Abstractions;

const string Usage = """
    list [--cache DIR]
    summarize FILE --model ID [--cache DIR] [--download]
    """;
const int MaxCharacters = 8000;

string? command = null, file = null, modelId = null, cache = null;
bool download = false;
for (int i = 0; i < args.Length; i++)
{
    if (args[i] == "--download") download = true;
    else if (args[i] == "--model" && i + 1 < args.Length) modelId = args[++i];
    else if (args[i] == "--cache" && i + 1 < args.Length) cache = Path.GetFullPath(args[++i]);
    else if (args[i].StartsWith('-')) return Fail(2, Usage);
    else if (command is null) command = args[i];
    else if (file is null) file = args[i];
    else return Fail(2, Usage);
}
bool list = command == "list" && file is null && modelId is null && !download;
if (!list && (command != "summarize" || file is null || modelId is null)) return Fail(2, Usage);

string text = "";
if (!list)
{
    if (!File.Exists(file)) return Fail(2, "File not found.");
    text = File.ReadAllText(file).Trim();
    if (text.Length is 0 or > MaxCharacters) return Fail(2, $"Use a text file of 1 to {MaxCharacters} characters.");
}

using var stop = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; stop.Cancel(); };
try
{
    var configuration = new Configuration
    {
        AppName = "FoundryLocalStarter", DisableNonessentialTelemetry = true, ModelCacheDir = cache
    };
    await FoundryLocalManager.CreateAsync(configuration, NullLogger.Instance, stop.Token);
    using var manager = FoundryLocalManager.Instance;
    var catalog = await manager.GetCatalogAsync(stop.Token);

    if (list)
    {
        var cached = await catalog.GetCachedModelsAsync(stop.Token);
        foreach (var item in cached) Console.WriteLine(item.Id);
        if (cached.Count == 0) Console.Error.WriteLine("No downloaded models in this cache.");
        return 0;
    }

    var model = await catalog.GetModelVariantAsync(modelId!, stop.Token);
    if (model is null) return Fail(3, "Model ID not found in the catalog.");
    if (!await model.IsCachedAsync(stop.Token))
    {
        var info = model.Info;
        Console.Error.WriteLine($"Model:   {model.Id}");
        Console.Error.WriteLine($"Size:    {(info.FileSizeMb is > 0 ? $"{info.FileSizeMb:N0} MB" : "not stated in the catalog")}");
        Console.Error.WriteLine($"License: {(string.IsNullOrWhiteSpace(info.License) ? "not stated in the catalog" : $"{info.License} {info.LicenseDescription}".Trim())}");
        if (!download) return Fail(3, "Model not downloaded. If you accept the size and license, add --download.");
        try { await model.DownloadAsync(percent => Console.Error.Write($"\rDownloading {percent:0}%"), stop.Token); }
        finally { Console.Error.WriteLine(); }
    }

    await model.LoadAsync(stop.Token);
    try
    {
        var summary = await Summarize(model, text, stop.Token);
        if (summary is null) return Fail(4, "No complete summary. Try shorter text or another model.");
        Console.WriteLine(summary);
        Console.Error.WriteLine("Draft from a local model. Check names, dates and decisions against the original.");
        return 0;
    }
    finally { await model.UnloadAsync(CancellationToken.None); }
}
catch (OperationCanceledException) { return Fail(130, "Cancelled."); }
catch (Exception e) { return Fail(4, $"Foundry Local failed: {e.Message}"); }

static async Task<string?> Summarize(IModel model, string text, CancellationToken ct)
{
    using var session = new ChatSession(model);
    session.SetStreaming(true);
    using var request = new Request();
    request.AddItem(MessageItem.User(
        "Summarize decisions and open questions in one or two sentences. Preserve names, dates and negations. " +
        "Do not add reasons the text does not give.\nText: " + text));
    request.SetOptions(new RequestOptions { Search = new SearchOptions { MaxOutputTokens = 256, Temperature = 0.0f } });
    if (!(await session.PreflightRequestAsync(request, ct)).Fits) return null;

    var draft = new System.Text.StringBuilder();
    await using var stream = session.ProcessStreamingRequestAsync(request, ct);
    await foreach (var item in stream)
        using (item)
            if (item is TextItem { Type: TextItemType.Default } part) draft.Append(part.Text);
    using var final = await stream.FinalResponse;
    // A reply cut off at the token limit can drop a negation, so treat it as no summary.
    return final.FinishReason == FinishReason.Stop && draft.ToString().Trim() is { Length: > 0 } done ? done : null;
}

static int Fail(int code, string message)
{
    Console.Error.WriteLine(message);
    return code;
}
