using System.Text;
using System.Text.Json;
using Microsoft.AI.Foundry.Local;
using Microsoft.Extensions.Logging.Abstractions;

// Keep a private handle for replies so library output cannot mix with them.
var output = new StreamWriter(Console.OpenStandardOutput(), new UTF8Encoding(false)) { AutoFlush = true };
Console.SetOut(TextWriter.Null);
Action<FoundryReply> say = reply => { lock (output) output.WriteLine(JsonSerializer.Serialize(reply)); };
void Say(FoundryReply reply) => say(reply);

if (args is ["--self-test"]) return await SelfTest();
var input = Console.OpenStandardInput();
if (input.ReadByte() != 1) return 2;
var work = Environment.GetEnvironmentVariable("EXPLORER_ANSWER_WORK");
FoundryRequest request;
using (var reader = new StreamReader(input, Encoding.UTF8))
    request = JsonSerializer.Deserialize<FoundryRequest>(await reader.ReadLineAsync() ?? "") ?? throw new InvalidDataException();
if (Problem(request) is { } invalid) { Say(new() { Done = true, Error = invalid }); return 0; }
if (!Path.IsPathFullyQualified(work ?? "")) return 2;

try
{
    // App data goes to the caller's temporary folder, so nothing is left in the user profile.
    var configuration = new Configuration
    {
        AppName = "LocalAIExplorer", AppDataDir = work, ModelCacheDir = request.Cache, DisableNonessentialTelemetry = true
    };
    await FoundryLocalManager.CreateAsync(configuration, NullLogger.Instance);
    using var manager = FoundryLocalManager.Instance;
    var catalog = await manager.GetCatalogAsync();
    if (request.Action == "catalog")
    {
        var entries = new List<CatalogEntry>();
        foreach (var family in await catalog.ListModelsAsync())
            foreach (var variant in family.Variants)
                entries.Add(await Describe(variant));
        Say(new() { Done = true, Models = [.. entries.DistinctBy(e => e.Id)] });
        return 0;
    }

    var model = await catalog.GetModelVariantAsync(request.Model);
    if (model is null) { Say(new() { Done = true, Error = "unknown" }); return 0; }
    var facts = await Describe(model);
    if (request.Action == "download")
    {
        Say(await Download(request, facts, () => model.DownloadAsync(percent => Say(new() { Percent = percent }))));
        return 0;
    }
    if (!facts.Cached) { Say(new() { Done = true, Error = "not-saved" }); return 0; }
    await model.LoadAsync();
    try
    {
        Say(request.Parts.Length == 0 ? await Answer(model, request.Text, request.History, false)
            : await SummarizeParts(request.Parts, part => Answer(model, part, [], true)));
    }
    finally { await model.UnloadAsync(); }
    return 0;
}
catch (Exception e)
{
    // The type is enough to diagnose. Messages can contain paths.
    Console.Error.WriteLine(e.GetType().Name);
    Say(new() { Done = true, Error = "failed" });
    return 0;
}

static async Task<CatalogEntry> Describe(IModel model) => new(model.Info.Id, model.Info.Task ?? "", model.Info.License ?? "",
    model.Info.LicenseDescription ?? "", model.Info.FileSizeMb ?? 0, await model.IsCachedAsync(), model.Info.Runtime?.DeviceType.ToString() ?? "");

static string? Problem(FoundryRequest request) =>
    !Path.IsPathFullyQualified(request.Cache) ? "bad-request" : request.Action switch
    {
        "catalog" => null,
        "download" => request.Model.Length > 0 ? null : "bad-request",
        "answer" when request.Parts.Length > 0 => request.Model.Length == 0 || request.Text.Length > 0 || request.History.Length > 0 ||
            request.Parts.Any(string.IsNullOrWhiteSpace) ? "bad-request"
            : request.Parts.Any(p => p.Length > FoundryLimits.PartCharacters) || request.Parts.Sum(p => p.Length) > FoundryLimits.Characters ? "too-long" : null,
        "answer" when request.Model.Length == 0 || request.History.Length % 2 != 0 || string.IsNullOrWhiteSpace(request.Text) => "bad-request",
        "answer" => request.Text.Length + request.History.Sum(h => h.Length) > FoundryLimits.Characters ? "too-long" : null,
        _ => "bad-request"
    };

static async Task<FoundryReply> Download(FoundryRequest request, CatalogEntry facts, Func<Task> start)
{
    if (facts.Cached) return new() { Done = true };
    if (facts.SizeMb <= 0 || facts.License.Length == 0 || facts.SizeMb != request.ApprovedMb || facts.License != request.ApprovedLicense)
        return new() { Done = true, Error = "changed" };
    await start();
    return new() { Done = true };
}

// A summary with a part missing could mislead, so one failed part means no result.
async Task<FoundryReply> SummarizeParts(string[] parts, Func<string, Task<FoundryReply>> summarize)
{
    var summaries = new List<string>();
    foreach (var part in parts)
    {
        var reply = await summarize(part);
        if (reply.Text is null) return reply;
        summaries.Add(reply.Text);
        if (summaries.Count < parts.Length) say(new() { Draft = "\n\n" });
    }
    return new() { Done = true, Text = string.Join("\n\n", summaries) };
}

async Task<FoundryReply> Answer(IModel model, string text, string[] history, bool summarize)
{
    using var session = new ChatSession(model);
    session.SetStreaming(true);
    using var message = new Request();
    for (int i = 0; i < history.Length; i++)
        message.AddItem(i % 2 == 0 ? MessageItem.User(history[i]) : MessageItem.Assistant(history[i]));
    message.AddItem(MessageItem.User(summarize ? Prompts.Summary + text : text));
    // Thinking counts too, and can be longer than the answer. A model with less room gets a lower limit.
    bool fits = false;
    foreach (int limit in summarize ? new[] { 2048, 512, 256 } : [2048, 512])
    {
        message.SetOptions(new RequestOptions { Search = new SearchOptions { MaxOutputTokens = limit, Temperature = 0.0f } });
        if (fits = (await session.PreflightRequestAsync(message)).Fits) break;
    }
    if (!fits) return new() { Done = true, Error = "too-long" };

    var draft = new StringBuilder();
    await using var stream = session.ProcessStreamingRequestAsync(message);
    await foreach (var item in stream)
        using (item)
            if (item is TextItem { Type: TextItemType.Default } part && part.Text.Length > 0)
            {
                draft.Append(part.Text);
                say(new() { Draft = part.Text });
            }
    using var final = await stream.FinalResponse;
    return Finish(final.FinishReason, draft.ToString());
}

// A reply cut off at the limit can drop a negation, so it is never returned.
static FoundryReply Finish(FinishReason reason, string draft) =>
    reason != FinishReason.Stop ? new() { Done = true, Error = reason == FinishReason.Length && draft.Length == 0 ? "no-answer" : "cut-off" }
    : draft.Trim() is { Length: > 0 } text ? new() { Done = true, Text = text } : new() { Done = true, Error = "empty" };

// Runs without the SDK's manager, a model or the network.
async Task<int> SelfTest()
{
    var root = Path.GetTempPath();
    static void Check(bool ok, string what) { if (!ok) throw new InvalidOperationException(what); }
    try
    {
        Check(Problem(new("catalog", "relative")) == "bad-request", "relative folder");
        Check(Problem(new("delete", root) { Model = "a:1" }) == "bad-request", "unknown action");
        Check(Problem(new("answer", root) { Model = "a:1", Text = " " }) == "bad-request", "blank text");
        Check(Problem(new("answer", root) { Model = "a:1", Text = new('x', FoundryLimits.Characters), History = ["y", "z"] }) == "too-long", "long text");
        Check(Problem(new("answer", root) { Model = "a:1", Text = "Hello" }) is null, "valid request");
        var parted = new FoundryRequest("answer", root) { Model = "a:1", Parts = ["One.", "Two."] };
        Check(Problem(parted) is null, "valid parts");
        Check(Problem(parted with { Parts = ["One.", new('x', FoundryLimits.PartCharacters + 1)] }) == "too-long", "long part");
        Check(Problem(parted with { Parts = ["One.", " "] }) == "bad-request", "blank part");
        say = _ => { };
        static FoundryReply Echo(string part) => new() { Done = true, Text = part };
        Check((await SummarizeParts(["1", "2"], p => Task.FromResult(Echo(p)))).Text == "1\n\n2", "joined parts");
        var broken = await SummarizeParts(["1", "2"], p => Task.FromResult(p == "1" ? Echo(p) : Finish(FinishReason.Length, "2")));
        Check(broken is { Error: "cut-off", Text: null }, "one failed part");
        Check(Finish(FinishReason.Length, "We will not") is { Error: "cut-off", Text: null }, "cut-off reply");
        Check(Finish(FinishReason.Length, "") is { Error: "no-answer", Text: null }, "only thinking");
        Check(Finish(FinishReason.Stop, " \n") is { Error: "empty" }, "empty reply");
        Check(Finish(FinishReason.Stop, " Done. ") is { Error: null, Text: "Done." }, "complete reply");

        int downloads = 0;
        Task Fake() { downloads++; return Task.CompletedTask; }
        var facts = new CatalogEntry("a:1", "", "mit", "", 10, false, "CPU");
        var approved = new FoundryRequest("download", root) { Model = "a:1", ApprovedMb = 10, ApprovedLicense = "mit" };
        Check((await Download(approved with { ApprovedMb = 0 }, facts, Fake)).Error == "changed", "no approval");
        Check((await Download(approved with { ApprovedLicense = "other" }, facts, Fake)).Error == "changed", "different license");
        Check((await Download(approved, facts with { SizeMb = 11 }, Fake)).Error == "changed", "different size");
        Check((await Download(approved with { ApprovedLicense = "" }, facts with { License = "" }, Fake)).Error == "changed", "no license");
        Check((await Download(approved, facts with { Cached = true }, Fake)).Error is null && downloads == 0, "already saved");
        Check((await Download(approved, facts, Fake)).Error is null && downloads == 1, "approved download");
        return 0;
    }
    catch (InvalidOperationException e) { Console.Error.WriteLine($"Self-test failed: {e.Message}"); return 1; }
}
