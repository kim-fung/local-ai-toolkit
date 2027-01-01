/*
MIT License

Copyright (c) 2026 Local AI Toolkit contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

#nullable enable
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Lait.Integration
{
    /// <summary>
    /// Chats with a model through the server that Ollama or LM Studio runs on this PC.
    /// The app must already be running. Only 127.0.0.1 is contacted, but that app could still
    /// pass a request on, so check its settings before sending private text.
    /// </summary>
    public sealed class LocalServer : IDisposable
    {
        const int MaxReply = 4 << 20;
        readonly HttpClient client;
        readonly TimeSpan limit;

        /// <param name="port">Usually 11434 for Ollama and 1234 for LM Studio. The app shows it if it uses another one.</param>
        /// <param name="timeout">Longest wait for one request. 10 minutes if not given, because loading a large model is slow.</param>
        public LocalServer(int port, TimeSpan? timeout = null)
        {
            limit = timeout ?? TimeSpan.FromMinutes(10);
            if (limit <= TimeSpan.Zero || limit > TimeSpan.FromDays(1)) throw new ArgumentOutOfRangeException(nameof(timeout));
            if (port is < 1 or > 65535) throw new ArgumentOutOfRangeException(nameof(port));
            // No proxy and no redirects, so a request cannot be sent to another computer.
            client = new(new SocketsHttpHandler { UseProxy = false, AllowAutoRedirect = false, UseCookies = false })
            { BaseAddress = new Uri($"http://127.0.0.1:{port}/"), Timeout = Timeout.InfiniteTimeSpan };
        }

        /// <summary>The model names this server accepts.</summary>
        public async Task<string[]> ListAsync(CancellationToken cancellation = default)
        {
            using var json = await SendAsync(new HttpRequestMessage(HttpMethod.Get, "v1/models"), cancellation).ConfigureAwait(false);
            if (!json.RootElement.TryGetProperty("data", out var data) || data.ValueKind != JsonValueKind.Array) throw new InvalidDataException("The server did not list its models.");
            return [.. data.EnumerateArray().Select(m => m.ValueKind == JsonValueKind.Object && m.TryGetProperty("id", out var id) && id.ValueKind == JsonValueKind.String ? id.GetString()! : "").Where(id => id.Length > 0)];
        }

        /// <summary>Sends one message and returns the whole reply. Throws if the reply was cut off.</summary>
        public async Task<string> AskAsync(string model, string message, CancellationToken cancellation = default)
        {
            ArgumentException.ThrowIfNullOrWhiteSpace(model);
            ArgumentException.ThrowIfNullOrWhiteSpace(message);
            if (model.EndsWith("cloud", StringComparison.OrdinalIgnoreCase)) throw new InvalidOperationException("That name is used for online models. Choose one saved on this PC.");
            // Check first, because some servers download or load another model for an unknown name.
            if (!(await ListAsync(cancellation).ConfigureAwait(false)).Contains(model, StringComparer.Ordinal)) throw new InvalidOperationException("The server does not list that model.");
            var body = JsonSerializer.Serialize(new { model, stream = false, temperature = 0, messages = new[] { new { role = "user", content = message } } });
            using var request = new HttpRequestMessage(HttpMethod.Post, "v1/chat/completions") { Content = new StringContent(body, Encoding.UTF8, "application/json") };
            using var json = await SendAsync(request, cancellation).ConfigureAwait(false);
            try
            {
                // LM Studio answers with the loaded model if the chosen one cannot chat. For a plain name it may add the version, as in "name@q4_k_m".
                if (json.RootElement.TryGetProperty("model", out var used) && used.GetString() is { } name && name != model && !name.StartsWith(model + "@", StringComparison.Ordinal))
                    throw new InvalidDataException($"The server used {name} instead. Unload it there and try again, or choose a model that can chat.");
                var choice = json.RootElement.GetProperty("choices")[0];
                if (choice.GetProperty("finish_reason").GetString() != "stop") throw new InvalidDataException("The reply was cut off.");
                var text = choice.GetProperty("message").GetProperty("content").GetString();
                if (await LimitIfCutAsync(model, json.RootElement, cancellation).ConfigureAwait(false) is > 0 and var tokens)
                    throw new InvalidDataException($"Ollama probably dropped the start of the text, because it is longer than its limit of {tokens} tokens. Use shorter text, or raise the context length in Ollama's settings.");
                return !string.IsNullOrWhiteSpace(text) ? text : throw new InvalidDataException("The reply was empty.");
            }
            catch (Exception ex) when (ex is KeyNotFoundException or InvalidOperationException or IndexOutOfRangeException) { throw new InvalidDataException("The server sent an unexpected reply."); }
        }

        // Ollama usually refuses a text that is over its limit. It can also drop the start, with any instruction there, and only its log says so.
        // It keeps half the limit and 2 or 3 tokens more, so a prompt of that size was probably cut. Another Ollama version may differ.
        async Task<int> LimitIfCutAsync(string model, JsonElement reply, CancellationToken cancellation)
        {
            if (!reply.TryGetProperty("system_fingerprint", out var maker) || maker.ValueKind != JsonValueKind.String || maker.GetString() != "fp_ollama") return 0;
            if (!reply.TryGetProperty("usage", out var usage) || usage.ValueKind != JsonValueKind.Object || !usage.TryGetProperty("prompt_tokens", out var count) ||
                count.ValueKind != JsonValueKind.Number || !count.TryGetInt32(out var used)) return 0;
            using var brief = CancellationTokenSource.CreateLinkedTokenSource(cancellation);
            brief.CancelAfter(TimeSpan.FromSeconds(5));
            try
            {
                using var json = await SendAsync(new HttpRequestMessage(HttpMethod.Get, "api/ps"), brief.Token).ConfigureAwait(false);
                foreach (var running in json.RootElement.GetProperty("models").EnumerateArray())
                    if (running.GetProperty("name").GetString() == model && running.GetProperty("context_length").GetInt32() is var limit && Math.Abs(limit / 2 + 2 - used) <= 1) return limit;
            }
            // The answer stands if this cannot be checked.
            catch (OperationCanceledException) when (!cancellation.IsCancellationRequested) { }
            catch (Exception ex) when (ex is HttpRequestException or InvalidDataException or IOException or TimeoutException or KeyNotFoundException or InvalidOperationException or FormatException) { }
            return 0;
        }

        /// <summary>The offered names, without those that look made for search instead of chat. Judged by name, so it can be wrong.</summary>
        public static string[] ChatNames(IEnumerable<string> offered) => [.. offered.Where(n => !Regex.IsMatch(n, "embed|bge|rerank", RegexOptions.IgnoreCase))];

        // What may follow the name in a file, without signs: "Q4_K_M.gguf", "IQ2_XXS", "BF16" or part 1 of 3.
        static readonly Regex FileVersion = new(@"\A(ud|i1)?([it]?q\d(k(xxs|xs|s|m|l|xl)?|xxs|xs|s|m|l|xl|nl|0|1|044|048|088)?|bf16|fp?(16|32))?(\d{5}of\d{5})?(gguf)?\z");

        /// <summary>
        /// Finds the offered name for a model file, or null if that is unclear. LM Studio names a model after its file,
        /// and adds "@q4_k_m" when it has more than one version of it. Only the version may be missing from the name, so
        /// "notes-4b" is not taken for Notes-4B-Long-Q4.gguf. With no file, only a single offered name is clear.
        /// </summary>
        public static string? FindName(IEnumerable<string> offered, string file)
        {
            static string Plain(string name) => Regex.Replace(name.ToLowerInvariant(), "[^a-z0-9]", "");
            var chat = ChatNames(offered);
            if (file.Length == 0) return chat.Length == 1 ? chat[0] : null;
            var target = Plain(file);
            var close = chat.Select(n => (Name: n, Key: Plain(n.Split('/')[^1])))
                .Where(n => n.Key.Length > 3 && target.StartsWith(n.Key, StringComparison.Ordinal) && FileVersion.IsMatch(target[n.Key.Length..])).ToArray();
            close = [.. close.Where(n => n.Key.Length == close.Max(c => c.Key.Length))];
            // The plain name could mean any version, so do not guess.
            return close.Length == 1 && !chat.Any(n => n.StartsWith(close[0].Name + "@", StringComparison.Ordinal)) ? close[0].Name : null;
        }

        /// <summary>Some models write their reasoning before the answer. Removes it.</summary>
        public static string WithoutThinking(string reply) => Regex.Replace(reply, @"\A\s*<think>.*?</think>", "", RegexOptions.Singleline).Trim();

        // Ollama 0.40 and LM Studio Bionic 1.2 both say: request (1240 tokens) exceeds the available context size (1024 tokens).
        static readonly Regex TooLong = new(@"exceeds the (?:available )?context (?:size|length|window)(?: \((\d{1,9}) tokens\))?", RegexOptions.IgnoreCase);

        async Task<JsonDocument> SendAsync(HttpRequestMessage request, CancellationToken cancellation)
        {
            using var clock = CancellationTokenSource.CreateLinkedTokenSource(cancellation);
            clock.CancelAfter(limit);
            try { return await ReadAsync(request, clock.Token).ConfigureAwait(false); }
            catch (OperationCanceledException) when (!cancellation.IsCancellationRequested) { throw new TimeoutException($"The server did not finish within {limit.TotalSeconds:N0} seconds."); }
        }

        async Task<JsonDocument> ReadAsync(HttpRequestMessage request, CancellationToken cancellation)
        {
            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellation).ConfigureAwait(false);
            using var stream = await response.Content.ReadAsStreamAsync(cancellation).ConfigureAwait(false);
            using var copy = new MemoryStream();
            var buffer = new byte[16_384];
            for (int n; (n = await stream.ReadAsync(buffer, cancellation).ConfigureAwait(false)) > 0;)
            {
                if (copy.Length + n > MaxReply) throw new InvalidDataException("The reply was too long.");
                copy.Write(buffer, 0, n);
            }
            if (response.StatusCode == HttpStatusCode.BadRequest && TooLong.Match(Encoding.UTF8.GetString(copy.GetBuffer(), 0, (int)copy.Length)) is { Success: true } said)
                throw new InvalidDataException($"The text is longer than the model's limit{(said.Groups[1].Success ? $" of {said.Groups[1].Value} tokens" : "")}. Use shorter text, or raise the context length in the app that runs the model.");
            if (response.StatusCode != HttpStatusCode.OK) throw new HttpRequestException($"The server answered {(int)response.StatusCode}.", null, response.StatusCode);
            try
            {
                var json = JsonDocument.Parse(copy.GetBuffer().AsMemory(0, (int)copy.Length));
                if (json.RootElement.ValueKind == JsonValueKind.Object) return json;
                json.Dispose();
            }
            catch (JsonException) { }
            throw new InvalidDataException("The server sent an unexpected reply.");
        }

        public void Dispose() => client.Dispose();
    }
}
