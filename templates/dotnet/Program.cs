using System;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.Tasks;

// Synthetic library notices and a 64 x 64 solid red PNG.
string[] notes = ["[A] Returns go in the blue box.", "[B] Printing is on level two."];
// Generated from opaque red pixels by tools/test-vision-fixture.ps1 -Generate in the source repository.
const string image = "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAA1ElEQVR4AWP4z8DwfyTjER8AIz4ARnwAjPgAGPEBMOIDYMQHwIgPgBEfACM+AEZ8AIz4ABjxATDiA2DEB8CID4ARHwAjPgBGfACM+AAY8QEw4gNgxAfAiA+AER8AIz4ARnwAjPgAGPEBMOIDYMQHwIgPgBEfACM+AEZ8AIz4ABjxATDiA2DEB8CID4ARHwAjPgBGfACM+AAY8QEw4gNgxAfAiA+AER8AIz4ARnwAjPgAGPEBMOIDYMQHwIgPgBEfACM+AEZ8AIz4ABjxATDiA2DEBwAAQ4jh0i5CI64AAAAASUVORK5CYII=";
var goal = args[0];
var question = goal switch {
    "chat" => "Welcome a reader to the library.",
    "vision" => "What color fills this square?",
    "search" => args.Length > 2 ? args[2] : "printing",
    "knowledge" => "Where do returns go?",
    _ => throw new ArgumentException("Unknown capability")
};
var terms = goal == "search" ? question.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries) : question.Split(' ');
if (goal == "search" && (terms.Length == 0 || terms.Any(t => t.Any(char.IsControl)))) {
    Console.Error.WriteLine("Enter some text to search.");
    return 1;
}
var matches = notes.Where(n => goal == "search"
    ? terms.All(t => n.Contains(t, StringComparison.OrdinalIgnoreCase))
    : terms.Any(t => t.Length > 4 && n.Contains(t, StringComparison.OrdinalIgnoreCase))).ToArray();
var sample = goal switch {
    "chat" => "Welcome! Ask about printing or returns.",
    "vision" => "Red (known fixture label, not classification).",
    "search" => matches.Length == 0 ? "No match." : string.Join("\n", matches),
    _ => matches.Length == 0 ? "No source." : "Source: " + matches[0]
};
Console.WriteLine($"{goal}: {string.Join(" ", terms)}");
if (args[1] == "smoke") {
    var expected = goal switch { "chat" => "Welcome!", "vision" => "Red", "search" => "[B] Printing", _ => "Source: [A] Returns" };
    if (!sample.StartsWith(expected, StringComparison.Ordinal) || Convert.FromBase64String(image)[0] != 137) return 1;
    string[] invalid = ["null", "[]", "42", "\"text\"", "false", "{}", "{\"response\":null}",
        "{\"response\":42}", "{\"response\":[]}", "{\"response\":{}}", "{\"response\":false}",
        "{\"response\":\"  \"}", "{\"response\":\"\\u001b\"}", "{\"response\":\"\\uD800\"}"];
    foreach (var json in invalid) {
        if (ReadReply(JsonSerializer.Deserialize<JsonElement>(json)) is not null) return 1;
    }
    if (ReadReply(JsonSerializer.Deserialize<JsonElement>("{\"response\":\"Hello\"}")) != "Hello") return 1;
    Console.WriteLine("PASS: synthetic provider replies");
    Console.WriteLine("PASS: offline sample");
}
if (args[1] == "local") {
    if (goal == "search") {
        Console.WriteLine("Local inference unavailable for search. No query sent.");
        Console.WriteLine("Sample (no inference): " + sample);
        return 2;
    }
    var model = Environment.GetEnvironmentVariable("WINAI_MODEL") ?? "";
    if (Regex.IsMatch(model, @"\A[a-zA-Z0-9][a-zA-Z0-9._-]*:[a-zA-Z0-9][a-zA-Z0-9._-]*\z") && !Regex.IsMatch(model, "cloud|remote", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)) {
        try {
            var prompt = (goal == "knowledge" ? "Answer only from these notices and cite their IDs. " : "")
                + question + "\n" + string.Join("\n", matches);
            string[] images = goal == "vision" ? [image] : [];
            using var http = new HttpClient(new HttpClientHandler { UseProxy = false, AllowAutoRedirect = false }) {
                Timeout = TimeSpan.FromSeconds(60), MaxResponseContentBufferSize = 131072
            };
            using var result = await http.PostAsJsonAsync("http://127.0.0.1:11434/api/generate",
                new { model, prompt, images, stream = false, options = new { num_predict = 96 } });
            result.EnsureSuccessStatusCode();
            var data = await result.Content.ReadFromJsonAsync<JsonElement>();
            if (ReadReply(data) is string reply) {
                Console.WriteLine("Local model (unverified): " + reply);
                return 0;
            }
        } catch (Exception ex) when (ex is HttpRequestException or OperationCanceledException or JsonException or System.IO.IOException) { }
    }
    Console.WriteLine("Local inference unavailable. Check WINAI_MODEL and the local service.");
}
Console.WriteLine("Sample (no inference): " + sample);
return args[1] == "local" ? 2 : 0;

static string? ReadReply(JsonElement data) {
    if (data.ValueKind != JsonValueKind.Object) return null;
    try {
        if (!data.TryGetProperty("response", out var field) || field.ValueKind != JsonValueKind.String) return null;
        var text = new string(field.GetString()!.Where(c => !char.IsControl(c)).ToArray());
        return string.IsNullOrWhiteSpace(text) ? null : text;
    } catch (InvalidOperationException) {
        // A JSON string can contain an undecodable surrogate escape.
        return null;
    }
}
