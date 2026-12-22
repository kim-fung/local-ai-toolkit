using Microsoft.AI.Foundry.Local;
using Microsoft.Extensions.Logging.Abstractions;

using var stop = new CancellationTokenSource(TimeSpan.FromMinutes(2));
Console.CancelKeyPress += (_, e) => { e.Cancel = true; stop.Cancel(); };
try
{
    Result result;
    using (var model = new NativeModel())
        result = await Workflow.Run(args, model, stop.Token);
    if (stop.IsCancellationRequested) result = new(130, "Cancelled or timed out.");
    if (result.Code == 0) Console.WriteLine(result.Text);
    else Console.Error.WriteLine(result.Text);
    return result.Code;
}
catch (Exception)
{
    Console.Error.WriteLine("Native runtime unavailable or cleanup failed.");
    return 4;
}

// The managed API check excludes the native runtime. Device behavior remains unverified.
sealed class NativeModel : ILocalModel, IDisposable
{
    const string Folder = @"C:\ProgramData\FoundryNotes\cpu-v1";
    const string Id = Workflow.Variant;
    FoundryLocalManager? manager;
    ICatalog? catalog;
    IModel? model;

    public bool Staged => File.Exists(Path.Combine(Folder, "genai_config.json"));
    public string? ConfirmedVariant => Environment.GetEnvironmentVariable("FOUNDRY_NOTES_VERIFIED");

    public async Task<bool> Registered(CancellationToken ct)
    {
        if (manager is null)
        {
            await FoundryLocalManager.CreateAsync(new Configuration
            {
                AppName = "FoundryNotes", UseSharedHost = false, DisableNonessentialTelemetry = true
            }, NullLogger.Instance, ct);
            manager = FoundryLocalManager.Instance;
        }
        catalog ??= await manager.GetCatalogAsync(CatalogType.Local, ct);
        model = await catalog.GetModelVariantAsync(Id, ct);
        return model is not null;
    }

    public async Task Register(CancellationToken ct)
    {
        var metadata = new ModelInfoBuilder()
            .SetStringProperty(ModelInfoPropertyKeys.Task, "chat-completion")
            .SetStringProperty(ModelInfoPropertyKeys.DisplayName, "Notes CPU")
            .SetStringProperty(ModelInfoPropertyKeys.DeviceType, "CPU")
            .SetStringProperty(ModelInfoPropertyKeys.ExecutionProvider, "CPUExecutionProvider")
            .SetIntProperty(ModelInfoPropertyKeys.ContextLength, 4096);
        ct.ThrowIfCancellationRequested();
        await catalog!.RegisterModelAsync(Folder, Id, metadata, ct);
    }

    public async Task<bool> Cached(CancellationToken ct) =>
        model!.Id == Id && await model.IsCachedAsync(ct) &&
        string.Equals(Path.TrimEndingDirectorySeparator(await model.GetPathAsync(ct)), Folder, StringComparison.OrdinalIgnoreCase);

    public async Task Load(CancellationToken ct) => await model!.LoadAsync(ct);
    public Task Unload(CancellationToken ct) => model!.UnloadAsync(ct);

    public INoteSession OpenSession() => new NativeSession(model!);

    public void Dispose() => manager?.Dispose();
}

sealed class NativeSession(IModel model) : INoteSession
{
    readonly ChatSession session = new(model);
    public ulong Turns => session.TurnCount;
    public void Dispose() => session.Dispose();

    public async Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        if (Turns == 0) session.SetStreaming(true);
        using var request = new Request();
        request.AddItem(MessageItem.User(prompt));
        request.SetOptions(new RequestOptions {
            Search = new SearchOptions { MaxOutputTokens = 192, Temperature = 0.0f }
        });
        if (!(await session.PreflightRequestAsync(request, ct)).Fits) return false;
        ct.ThrowIfCancellationRequested();
        await using var stream = session.ProcessStreamingRequestAsync(request, ct);
        await foreach (var item in stream)
        {
            using (item)
            {
                ct.ThrowIfCancellationRequested();
                if (item is TextItem { Type: TextItemType.Default } text) append(text.Text);
            }
        }
        using var final = await stream.FinalResponse;
        ct.ThrowIfCancellationRequested();
        return final.FinishReason == FinishReason.Stop;
    }
}
