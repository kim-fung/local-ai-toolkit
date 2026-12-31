using System.Diagnostics;
using System.Text.Json;
using Lait.Integration;

const string Usage = """
    models [--cache DIR]                         Models already on this PC
    catalog [--cache DIR]                        Chat models you could download
    hardware                                     GPU and NPU support for this PC
    info MODEL [--cache DIR]                     Size, license and location
    download MODEL [--cache DIR] [--yes]         Show size and license; --yes downloads
    check [--model MODEL] [--cache DIR]          Send one short message and show the reply and time
    summarize FILE [--model MODEL] [--cache DIR]
    ask QUESTION --folder DIR [--model MODEL] [--cache DIR]
    chat [--model MODEL] [--cache DIR]
    sample                                       Built-in example, no model

    model.json holds the model and folder to use when you leave out --model or --cache.
    Add --hardware NAME to any command except hardware and sample to use a GPU or NPU.
    The first time, this downloads support files from its maker.
    """;
const int MaxCharacters = 60_000;

var words = new List<string>();
var seen = new HashSet<string>();
string? modelId = null, cache = null, folder = null, hardware = null;
bool yes = false;
for (int i = 0; i < args.Length; i++)
{
    if (args[i] is "--model" or "--cache" or "--hardware" or "--folder" &&
        (!seen.Add(args[i]) || i + 1 == args.Length || args[i + 1].StartsWith("--") || string.IsNullOrWhiteSpace(args[i + 1]))) return Fail(2, Usage);
    if (args[i] == "--yes") yes = true;
    else if (args[i] == "--model") modelId = args[++i];
    else if (args[i] == "--cache") cache = Path.GetFullPath(args[++i]);
    else if (args[i] == "--hardware") hardware = args[++i];
    else if (args[i] == "--folder") folder = Path.GetFullPath(args[++i]);
    else if (args[i].StartsWith("--")) return Fail(2, Usage);
    else words.Add(args[i]);
}
string command = words.FirstOrDefault() ?? "";
bool usesModel = command is "summarize" or "ask" or "chat" or "check";
try
{
    var file = Path.Combine(AppContext.BaseDirectory, "model.json");
    var saved = File.Exists(file) ? JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(file)) : null;
    if (usesModel && string.IsNullOrWhiteSpace(modelId)) modelId = saved?.GetValueOrDefault("model") is { Length: > 0 } name ? name : null;
    if (cache is null && saved?.GetValueOrDefault("cache") is { Length: > 0 } place) cache = Path.GetFullPath(Environment.ExpandEnvironmentVariables(place));
}
catch (JsonException) { return Fail(2, "model.json is not valid. It needs \"model\" and \"cache\", both in quotes."); }
int expected = command is "models" or "catalog" or "hardware" or "chat" or "check" or "sample" or "smoke" ? 1 : 2;
if (command is not ("models" or "catalog" or "hardware" or "info" or "download" or "sample" or "smoke") && !usesModel || words.Count != expected ||
    !usesModel && modelId is not null || (command == "ask") != folder is not null || yes && command != "download" ||
    hardware is not null && command is "hardware" or "sample" or "smoke")
    return Fail(2, Usage);
if (usesModel && modelId is null) return Fail(2, "Choose a model with --model, or put its name in model.json. See: models");

if (command is "sample" or "smoke") return Sample(command == "smoke");

string text = "";
var passages = new List<string>();
var sources = new List<string>();
if (command == "summarize")
{
    if (!File.Exists(words[1])) return Fail(2, "File not found.");
    text = File.ReadAllText(words[1]).Trim();
    if (text.Length is 0 or > MaxCharacters) return Fail(2, $"Use a text file of 1 to {MaxCharacters:N0} characters.");
}
if (command == "ask" && Read(folder!, passages, sources) is { } problem) return Fail(2, problem);

using var stop = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; stop.Cancel(); };
try
{
    await using var local = await LocalFoundry.StartAsync("LaitFoundryStarter", cache, stop.Token);
    if (command == "hardware")
    {
        var offered = local.ListHardware();
        foreach (var item in offered) Console.WriteLine(item.Name);
        Console.Error.WriteLine(offered.Count == 0 ? "No GPU or NPU support is offered for this PC. Models run on the CPU."
            : "To use one, add --hardware NAME to other commands. The first time, this downloads it. Its maker's license applies.");
        return 0;
    }
    if (hardware is not null)
    {
        if (!local.ListHardware().Any(h => string.Equals(h.Name, hardware, StringComparison.OrdinalIgnoreCase)))
            return Fail(3, "This PC does not offer that hardware support. See: hardware");
        Console.Error.WriteLine($"Setting up {hardware}");
        try { await local.UseHardwareAsync(hardware, percent => Console.Error.Write($"\r{percent:0}%"), stop.Token); }
        catch (Exception e) when (e is not OperationCanceledException) { return Fail(5, $"Could not set up {hardware}: {e.Message}"); }
        finally { Console.Error.WriteLine(); }
    }
    if (command == "catalog")
    {
        var offered = await local.CatalogAsync(stop.Token);
        foreach (var item in offered)
            Console.WriteLine($"{item.Device ?? "?",-4} {(item.SizeMb is { } size ? $"{size:N0} MB" : "size unknown"),12}  {item.License ?? "license unknown",-16} {item.Id}{(item.Downloaded ? " (on this PC)" : "")}");
        Console.Error.WriteLine(offered.Count == 0 ? "No models found. Check your connection."
            : hardware is null ? "GPU and NPU models can be hidden until you add --hardware NAME. See: hardware" : "No model was downloaded.");
        return 0;
    }
    if (command == "models")
    {
        var found = await local.ListAsync(stop.Token);
        foreach (var item in found) Console.WriteLine(item.Id);
        if (found.Count == 0) Console.Error.WriteLine("No downloaded models in this folder.");
        return 0;
    }

    var id = usesModel ? modelId! : words[1];
    var model = await local.FindAsync(id, stop.Token);
    if (model is null) return Fail(3, "Model ID not found. Check the spelling, your connection if it is not downloaded yet, and --hardware if it needs a GPU or NPU.");
    if (command is "info" or "download")
    {
        Console.WriteLine($"Model:    {model.Id}");
        Console.WriteLine($"Made for: {model.Device ?? "unknown"}");
        Console.WriteLine($"Size:     {(model.SizeMb is { } mb ? $"{mb:N0} MB" : "unknown")}");
        Console.WriteLine($"License:  {model.License ?? "unknown"}{(model.LicenseDetails is { } more ? $" ({more})" : "")}");
        Console.WriteLine($"On PC:    {model.Folder ?? "no"}");
        if (command == "info" || model.Downloaded) return 0;
        if (!yes) { Console.WriteLine("No model downloaded. If you accept the size and license, repeat with --yes."); return 0; }
        try { await local.DownloadAsync(id, percent => Console.Error.Write($"\rDownloading {percent:0}%"), stop.Token); }
        finally { Console.Error.WriteLine(); }
        Console.WriteLine("Downloaded.");
        return 0;
    }
    if (!model.Downloaded) return Fail(3, $"Model not downloaded. See its size and license first: download {id}");
    if (hardware is not null && model.Device == "CPU") Console.Error.WriteLine("This model is made for the CPU, so --hardware does not speed it up. See: catalog --hardware NAME");
    var clock = Stopwatch.StartNew();
    await local.LoadAsync(id, stop.Token);
    if (command == "check")
    {
        var loaded = clock.Elapsed;
        var reply = await local.ReplyAsync("Reply with one short sentence that says hello.", stop.Token);
        if (reply is null) return Fail(4, "The model started but gave no complete reply.");
        Console.WriteLine($"{id} answered: {reply}");
        Console.WriteLine($"It took {loaded.TotalSeconds:0.0} s to load and {(clock.Elapsed - loaded).TotalSeconds:0.0} s to reply. This shows it runs, not that its answers are right.");
        return 0;
    }

    if (command == "summarize")
    {
        var summaries = await local.SummarizeAsync(text, stop.Token);
        if (summaries is null) return Fail(4, "No complete summary. Try shorter text or another model.");
        foreach (var summary in summaries) Console.WriteLine(summaries.Count > 1 ? $"- {summary}" : summary);
        Console.Error.WriteLine("Draft from a local model. Check names, dates and decisions against the original.");
        foreach (var line in SummaryCheck.Describe(text, string.Join("\n", summaries))) Console.Error.WriteLine(line);
        return 0;
    }
    if (command == "ask")
    {
        var answer = await local.AskAsync(words[1], passages, stop.Token);
        if (answer is null) { Console.WriteLine("No supported answer found in these files."); Console.Error.WriteLine("Small models can miss an answer that is there, so check the files yourself."); return 0; }
        Console.WriteLine(answer.Text);
        Console.WriteLine($"Source: {sources[answer.Index]}: \"{answer.Passage}\"");
        Console.Error.WriteLine("Check the answer against the source.");
        return 0;
    }

    Console.Error.WriteLine("Type a message. /clear forgets the conversation, an empty line ends it.");
    while (true)
    {
        Console.Error.Write("> ");
        var line = Console.ReadLine();
        if (string.IsNullOrWhiteSpace(line)) return stop.IsCancellationRequested ? 130 : 0;
        if (line.Trim() == "/clear") { local.ClearChat(); continue; }
        Console.WriteLine(await local.ReplyAsync(line, stop.Token) ?? "No complete reply. Try a shorter question or /clear.");
    }
}
catch (OperationCanceledException) { return Fail(130, "Cancelled."); }
catch (Exception e) { return Fail(4, $"Foundry Local failed: {e.Message}"); }

static string? Read(string folder, List<string> passages, List<string> sources)
{
    if (!Directory.Exists(folder)) return "Folder not found.";
    int total = 0;
    foreach (var file in Directory.EnumerateFiles(folder).Where(f => Path.GetExtension(f).ToLowerInvariant() is ".txt" or ".md").Order())
    {
        if (new FileInfo(file).Length > 1_000_000 || passages.Count > 2000) return "Too much text. Use a smaller folder.";
        foreach (var block in File.ReadAllText(file).ReplaceLineEndings("\n").Split("\n\n"))
            foreach (var part in LocalFoundry.Split(block, 1000)) { passages.Add(part); sources.Add(Path.GetFileName(file)); }
        total++;
    }
    return total == 0 ? "No .txt or .md files in this folder." : passages.Count == 0 ? "The files are empty." : null;
}

static int Sample(bool smoke)
{
    const string note = "The walk goes ahead on Sunday unless it rains. Kofi decides by 8 am.\n\nTara will bring the map.";
    string[] notices = ["The library opens at nine.", "Bikes go behind the hall."];
    var conditions = SummaryCheck.SentencesToCheck(note);
    var hit = LocalFoundry.Rank("Where do bikes go?", notices);
    Console.WriteLine($"Sample (no model): \"{conditions[0]}\" needs checking in any summary.");
    Console.WriteLine($"Sample (no model): \"Where do bikes go?\" finds \"{notices[hit[0]]}\"");
    if (!smoke) return 0;
    var longText = string.Join("\n\n", Enumerable.Range(1, 400).Select(n => $"Item {n} is agreed. Nobody objected."));
    var parts = LocalFoundry.Split(longText);
    Check(conditions.Count == 1);
    Check(SummaryCheck.Compare(note, "The walk goes ahead on Sunday if it rains.").Changed.Count == 1 && SummaryCheck.Compare(note, "Sunday's walk goes ahead unless it rains.").Changed.Count == 0);
    Check(SummaryCheck.Compare(note, "Kofi decides by 9 am.").New.Count == 1);
    Check(hit.Count == 1 && LocalFoundry.Rank("Is there a swimming pool?", notices).Count == 0);
    Check(parts.Count > 1 && parts.All(p => p.Length <= LocalFoundry.PartCharacters) && string.Join("\n\n", parts) == longText);
    Check(LocalFoundry.Split(new string('x', 25), 10).Sum(p => p.Length) == 25 && LocalFoundry.Split("  ").Count == 0);
    Console.WriteLine("PASS: sentences to check, passage search and long text splitting. No model was started.");
    return 0;
}

static void Check(bool ok, [System.Runtime.CompilerServices.CallerArgumentExpression(nameof(ok))] string? what = null)
{
    if (!ok) throw new UnreachableException(what);
}

static int Fail(int code, string message)
{
    Console.Error.WriteLine(message);
    return code;
}
