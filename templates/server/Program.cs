using System.Diagnostics;
using System.Text.Json;
using System.Text.RegularExpressions;
using Lait.Integration;

const string Usage = """
    check                Send one short message and show the reply and time
    ask "QUESTION"       Send one message. Nothing is remembered between messages
    summarize FILE       Shorten a text file and point at likely mistakes
    models               The names the app offers
    sample               Built-in example, no model

    model.json holds the app, port and model. Add --model NAME or --port NUMBER to use another one.
    """;
const int MaxCharacters = 8_000;

string? model = null;
int? port = null;
var words = new List<string>();
for (int i = 0; i < args.Length; i++)
{
    if (args[i] is "--model" or "--port")
    {
        if (i + 1 == args.Length || string.IsNullOrWhiteSpace(args[i + 1])) return Fail(2, Usage);
        if (args[i++] == "--model") model = args[i];
        else if (int.TryParse(args[i], out var number) && number is > 0 and < 65536) port = number;
        else return Fail(2, Usage);
    }
    else if (args[i].StartsWith("--")) return Fail(2, Usage);
    else words.Add(args[i]);
}
string command = words.FirstOrDefault() ?? "";
if (command is not ("check" or "ask" or "summarize" or "models" or "sample" or "smoke") || words.Count != (command is "ask" or "summarize" ? 2 : 1)) return Fail(2, Usage);
if (command is "sample" or "smoke") return Sample();

Settings settings;
try
{
    settings = JsonSerializer.Deserialize<Settings>(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "model.json")), JsonSerializerOptions.Web) ?? throw new JsonException();
    port ??= settings.Port is > 0 and < 65536 ? settings.Port : throw new JsonException();
}
catch (Exception e) when (e is JsonException or IOException) { return Fail(2, "model.json is missing or not valid. See README.md."); }
if (string.IsNullOrWhiteSpace(model)) model = settings.Model;
var app = settings.App ?? "The app";

string text = command == "ask" ? words[1].Trim() : "";
if (command == "summarize")
{
    if (!File.Exists(words[1])) return Fail(2, "File not found.");
    text = File.ReadAllText(words[1]).Trim();
    if (text.Length is 0 or > MaxCharacters) return Fail(2, $"Use a text file of 1 to {MaxCharacters:N0} characters.");
}
else if (command == "ask" && text.Length == 0) return Fail(2, Usage);

using var stop = new CancellationTokenSource();
Console.CancelKeyPress += (_, e) => { e.Cancel = true; stop.Cancel(); };
using var server = new LocalServer(port.Value);
string[] offered;
try { offered = await server.ListAsync(stop.Token); }
catch (OperationCanceledException) { return Fail(130, "Cancelled."); }
catch (Exception e) when (e is HttpRequestException or InvalidDataException or IOException or TimeoutException)
{
    return Fail(3, $"{app} did not answer on port {port}. {(app == "LM Studio" ? "Start its server on the Developer page" : $"Start {app}")}, then try again.");
}
if (command == "models")
{
    foreach (var name in offered) Console.WriteLine(name);
    return 0;
}
if (string.IsNullOrWhiteSpace(model))
{
    model = Pick(offered, settings.File ?? "");
    if (model is null) return Fail(3, $"Choose one of these names. Put it in model.json as \"model\", or add --model NAME.\n{string.Join("\n", ChatNames(offered).Select(n => "  " + n))}");
    Console.Error.WriteLine($"Using {model}. To always use it, put that name in model.json.");
}
else if (!offered.Contains(model)) return Fail(3, $"{app} does not list {model}. See: models");

try
{
    var clock = Stopwatch.StartNew();
    var reply = Clean(await server.AskAsync(model, command switch
    {
        "check" => "Reply with one short sentence that says hello.",
        "ask" => text,
        _ => "Shorten this text. Keep every decision, task, name, date, number, condition and \"not\". " +
            "If the text says something is unknown, undecided or not done, say so. Leave out small talk. Add nothing. " +
            "Reply with short sentences only.\nText: " + text
    }, stop.Token));
    if (reply.Length == 0) return Fail(4, "No complete reply. Try another model.");
    if (command == "check")
    {
        Console.WriteLine($"{model} answered: {reply}");
        Console.WriteLine($"It took {clock.Elapsed.TotalSeconds:0.0} s, with loading. This shows it runs, not that its answers are right.");
        return 0;
    }
    Console.WriteLine(reply);
    if (command == "summarize")
    {
        Console.Error.WriteLine("Draft from a local model. Check names, dates and decisions against the original.");
        foreach (var line in SummaryCheck.Describe(text, reply)) Console.Error.WriteLine(line);
    }
    return 0;
}
catch (OperationCanceledException) { return Fail(130, "Cancelled."); }
catch (InvalidDataException e) { return Fail(4, $"{(command == "summarize" ? "No complete summary" : "No complete reply")}. {e.Message}"); }
catch (Exception e) when (e is HttpRequestException or InvalidOperationException or IOException or TimeoutException) { return Fail(5, e.Message); }

// LM Studio names a model after its file, and adds "@q4_k_m" when it has more than one version of it.
static string? Pick(string[] offered, string file)
{
    static string Plain(string name) => Regex.Replace(name.ToLowerInvariant(), "[^a-z0-9]", "");
    var chat = ChatNames(offered);
    if (file.Length == 0) return chat.Length == 1 ? chat[0] : null;
    var target = Plain(file);
    var close = chat.Select(n => (Name: n, Key: Plain(n.Split('/')[^1]))).Where(n => n.Key.Length > 3 && target.StartsWith(n.Key)).ToArray();
    close = close.Where(n => n.Key.Length == close.Max(c => c.Key.Length)).ToArray();
    // The plain name could mean any version, so do not guess.
    return close.Length == 1 && !chat.Any(n => n.StartsWith(close[0].Name + "@")) ? close[0].Name : null;
}

static string[] ChatNames(string[] offered) => offered.Where(n => !Regex.IsMatch(n, "embed|bge|rerank", RegexOptions.IgnoreCase)).ToArray();

// Some models write their reasoning before the answer.
static string Clean(string reply) => Regex.Replace(reply, @"\A\s*<think>.*?</think>", "", RegexOptions.Singleline).Trim();

static int Sample()
{
    const string note = "The walk goes ahead on Sunday unless it rains.", wrong = "The walk goes ahead on Sunday if it rains.";
    Console.WriteLine($"Sample (no model). Text:    {note}");
    Console.WriteLine($"Sample (no model). Summary: {wrong}");
    Console.WriteLine($"The check points at: {SummaryCheck.Compare(note, wrong).Changed.Single()}");
    string[] names = ["maker/tiny-3b", "tiny-3b-long", "text-embedding-x"], versions = ["a-model", "a-model@q4", "a-model@q8"];
    if (Pick(names, "Tiny-3B-Q4_K_M.gguf") != names[0] || Pick(names, "Tiny-3B-Long-Q4.gguf") != names[1] || Pick(names, "Other.gguf") is not null || Pick(names, "") is not null || Pick(names[1..], "") != names[1] ||
        Pick(versions, "a-model-q4.gguf") != versions[1] || Pick(versions, "a-model-q6.gguf") is not null || Clean("<think>hm</think>\n Yes.") != "Yes.") return Fail(1, "FAILED: built-in checks");
    Console.WriteLine("PASS: summary check and model names. No model was started.");
    return 0;
}

static int Fail(int code, string message)
{
    Console.Error.WriteLine(message);
    return code;
}

sealed record Settings(string? App, int Port, string? Model, string? File);
