using System;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Json;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace Desk;

public record Request(string Goal, string Question, Sign? Image = null);

public interface IProvider
{
    Task<string> AnswerAsync(Request request, CancellationToken token);
}

public sealed class Rules : IProvider
{
    public static readonly string[] Notices = [
        "Hours: The library opens at 9 am on weekdays.",
        "Returns: Leave books in the blue box by the entrance.",
        "Printing: The printer is on level two."
    ];

    public Task<string> AnswerAsync(Request request, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        if (request.Goal == "search")
        {
            var words = request.Question.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (words.Length == 0) return Task.FromResult("Enter some text");
            var results = Notices.Where(note => words.All(word => note.Contains(word, StringComparison.OrdinalIgnoreCase))).ToArray();
            return Task.FromResult(results.Length == 0 ? "No match. Try hours, returns or printing." : string.Join("\n", results));
        }
        var terms = request.Question.ToLowerInvariant().Split([' ', '?', '.', ','], StringSplitOptions.RemoveEmptyEntries)
            .Where(term => term.Length > 3 && term is not ("where" or "what" or "does" or "when" or "library"));
        var hits = Notices.Where(note => terms.Any(t => note.Contains(t, StringComparison.OrdinalIgnoreCase))).ToArray();
        var answer = request.Goal switch
        {
            "vision" => request.Image!.Describe(),
            "ocr" => request.Image!.Read(),
            "chat" when request.Question.StartsWith("hello", StringComparison.OrdinalIgnoreCase) =>
                "Hello! Ask me about hours, returns or printing.",
            _ when hits.Length == 0 => "No match. Try hours, returns or printing.",
            "knowledge" => hits[0] + $"\nSource: Notice {Array.IndexOf(Notices, hits[0]) + 1}",
            "chat" => "Here's what I found: " + hits[0].Split(": ")[1],
            _ => throw new ArgumentException(nameof(request))
        };
        return Task.FromResult(answer);
    }
}

// Only construct for an explicitly approved local model. No discovery or pulls.
public sealed class Ollama(string model) : IProvider
{
    static readonly HttpClient Client = new(new HttpClientHandler { UseProxy = false, AllowAutoRedirect = false })
    {
        Timeout = TimeSpan.FromSeconds(60), MaxResponseContentBufferSize = 128 * 1024
    };

    public async Task<string> AnswerAsync(Request request, CancellationToken token)
    {
        string[] images = request.Image is null ? [] : [Convert.ToBase64String(await request.Image.PngAsync())];
        var prompt = request.Goal switch
        {
            "vision" => "Describe the sign's background color and lettering in one sentence.",
            "ocr" => "Transcribe the sign exactly. Return only the letters.",
            "chat" => "Reply conversationally in two sentences. " + request.Question,
            "knowledge" => "Answer only from the notices and cite the notice title."
                + "\n" + string.Join("\n", Rules.Notices) + "\nQuestion: " + request.Question,
            _ => throw new NotSupportedException("No model for this capability.")
        };
        using var response = await Client.PostAsJsonAsync("http://127.0.0.1:11434/api/generate",
            new { model, prompt, images, stream = false, options = new { num_predict = 160 } }, token);
        response.EnsureSuccessStatusCode();
        var json = await response.Content.ReadFromJsonAsync<JsonElement>(token);
        var text = json.GetProperty("response").GetString();
        return !string.IsNullOrWhiteSpace(text) ? text.Trim() : throw new JsonException();
    }
}
