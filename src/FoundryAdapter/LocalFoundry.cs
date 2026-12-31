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
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AI.Foundry.Local;
using Microsoft.Extensions.Logging.Abstractions;

namespace Lait.Integration;

/// <summary>Facts to show before a download. Size and license are null when the catalog does not give them.</summary>
public sealed record LocalModel(string Id, string? License, string? LicenseDetails, double? SizeMb, bool Downloaded, string? Folder, string? Device = null);

/// <summary>GPU or NPU support Foundry Local offers this PC. Ready means it is set up in this process.</summary>
public sealed record LocalHardware(string Name, bool Ready);

/// <summary>An answer and the passage it cites.</summary>
public sealed record LocalAnswer(string Text, int Index, string Passage);

/// <summary>Summaries, chat and document answers from a Foundry Local model. Needs Microsoft.AI.Foundry.Local 2.5.0. One instance per process and one request at a time.</summary>
public sealed class LocalFoundry : IAsyncDisposable
{
    public const int PartCharacters = 600;
    const int MaxTokens = 512, MaxTurns = 8;
    static readonly Regex Risky = new(@"\b(if|unless|until|except|provided|depends?|depending|only|as long as|not|no|nobody|none|never|neither|nor|without|cannot|\w+n['\u2019]t)\b",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex Condition = new(@"\b(if|unless|until|except|provided|depends?|depending|only|as long as)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex Negative = new(@"\b(not|no|nobody|none|nothing|never|neither|nor|without|cannot|\w+n['\u2019]t|un\w+ed|reject\w*|refus\w*|declin\w*)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    static readonly Regex NamesHardware = new(@"""provider_options""\s*:\s*\[\s*[^\]\s]", RegexOptions.CultureInvariant);
    static readonly HashSet<string> Common = new(("a an and any are as at be been by can could did do does for from had has have how i in is it its " +
        "me my of on or our should so that the their there they this to was we were what when where which who whose why will with would you your").Split(' '));

    readonly FoundryLocalManager manager;
    readonly ICatalog catalog;
    readonly string folder;
    readonly Dictionary<string, IModel> opened = new(StringComparer.Ordinal);
    readonly List<string> registered = new();
    readonly List<(string User, string Reply)> turns = new();
    IModel? model;
    bool hardwareReady;

    LocalFoundry(FoundryLocalManager manager, ICatalog catalog, string folder) => (this.manager, this.catalog, this.folder) = (manager, catalog, folder);

    /// <summary>Start the SDK. It tries to reach the model catalog and continues without it. No model is downloaded.</summary>
    public static async Task<LocalFoundry> StartAsync(string appName, string? cache = null, CancellationToken cancellation = default)
    {
        var settings = new Configuration { AppName = appName, DisableNonessentialTelemetry = true, ModelCacheDir = cache };
        await FoundryLocalManager.CreateAsync(settings, NullLogger.Instance, cancellation).ConfigureAwait(false);
        var manager = FoundryLocalManager.Instance;
        // The SDK's default folder when no cache is given.
        var folder = cache ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "." + appName, "cache", "models");
        try { return new LocalFoundry(manager, await manager.GetCatalogAsync(cancellation).ConfigureAwait(false), folder); }
        catch { manager.Dispose(); throw; }
    }

    /// <summary>Models already on this PC.</summary>
    public async Task<IReadOnlyList<LocalModel>> ListAsync(CancellationToken cancellation = default)
    {
        var found = new List<LocalModel>();
        foreach (var item in await catalog.GetCachedModelsAsync(cancellation).ConfigureAwait(false))
            found.Add(await Describe(item, cancellation).ConfigureAwait(false));
        foreach (var (id, path) in Downloads())
            if (!found.Any(m => m.Id == id)) found.Add(new LocalModel(id, null, null, null, true, path));
        return found;
    }

    /// <summary>Chat models Foundry Local offers this PC. GPU and NPU models can be missing until UseHardwareAsync has run in this process.</summary>
    public async Task<IReadOnlyList<LocalModel>> CatalogAsync(CancellationToken cancellation = default)
    {
        var found = new List<LocalModel>();
        foreach (var family in await catalog.ListModelsAsync(cancellation).ConfigureAwait(false))
            foreach (var item in family.Variants)
                if (item.Info.Task is null or "" || item.Info.Task.Contains("chat", StringComparison.OrdinalIgnoreCase))
                    found.Add(await Describe(item, cancellation).ConfigureAwait(false));
        return found.DistinctBy(m => m.Id).OrderBy(m => m.SizeMb ?? double.MaxValue).ToArray();
    }

    /// <summary>GPU and NPU support offered for this PC. Downloads nothing.</summary>
    public IReadOnlyList<LocalHardware> ListHardware() => manager.DiscoverEps().Select(e => new LocalHardware(e.Name, e.IsRegistered)).ToArray();

    /// <summary>Set up GPU or NPU support by name. Needed once in every process, and downloads it if this PC does not have it, so ask first.</summary>
    public async Task UseHardwareAsync(string name, Action<double>? progress = null, CancellationToken cancellation = default)
    {
        var match = ListHardware().FirstOrDefault(h => string.Equals(h.Name, name, StringComparison.OrdinalIgnoreCase))
            ?? throw new ArgumentException("Foundry Local does not offer that hardware support on this PC.", nameof(name));
        if (match.Ready) { hardwareReady = true; return; }
        // Always pass a name. An empty list means every provider.
        var result = await manager.DownloadAndRegisterEpsAsync(new[] { match.Name }, (_, percent) => progress?.Invoke(percent), cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (!ListHardware().Any(h => h.Name == match.Name && h.Ready)) throw new InvalidOperationException($"{match.Name} could not be set up. {result.Status}".Trim());
        hardwareReady = true;
    }

    /// <summary>Size, license and location of an exact model ID, or null if it is unknown.</summary>
    public async Task<LocalModel?> FindAsync(string id, CancellationToken cancellation = default) =>
        await Open(id, cancellation).ConfigureAwait(false) is { } item
            ? await Describe(item, cancellation).ConfigureAwait(false) : null;

    /// <summary>Download a model. Call only after showing its size and license and getting a clear yes.</summary>
    public async Task DownloadAsync(string id, Action<float>? progress = null, CancellationToken cancellation = default)
    {
        var item = await Open(id, cancellation).ConfigureAwait(false)
            ?? throw new InvalidOperationException("Model ID not found.");
        await item.DownloadAsync(progress, cancellation).ConfigureAwait(false);
    }

    /// <summary>Load a downloaded model. Never downloads one.</summary>
    public async Task LoadAsync(string id, CancellationToken cancellation = default)
    {
        var next = await Open(id, cancellation).ConfigureAwait(false);
        if (next is null || !await next.IsCachedAsync(cancellation).ConfigureAwait(false))
            throw new InvalidOperationException("Model not downloaded.");
        await UnloadAsync().ConfigureAwait(false);
        await next.LoadAsync(cancellation).ConfigureAwait(false);
        model = next;
    }

    /// <summary>One summary per part, in order. Null if any part has no complete summary, so a gap is never hidden.</summary>
    public async Task<IReadOnlyList<string>?> SummarizeAsync(string text, CancellationToken cancellation = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(text);
        var summaries = new List<string>();
        foreach (var part in Split(text))
        {
            var summary = await Generate(new[] { MessageItem.User(
                "Shorten this text. Keep every decision, task, name, date, number, condition and \"not\". " +
                "If the text says something is unknown, undecided or not done, say so. Leave out small talk. Add nothing. " +
                "Reply with short sentences only.\nText: " + part) }, cancellation).ConfigureAwait(false);
            if (summary is null) return null;
            summaries.Add(summary);
        }
        return summaries;
    }

    /// <summary>Reply using earlier finished turns. A cancelled or cut-off reply returns no text and leaves no history.</summary>
    public async Task<string?> ReplyAsync(string message, CancellationToken cancellation = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(message);
        var items = new List<MessageItem> { MessageItem.System("Answer briefly. Say so when you do not know.") };
        foreach (var turn in turns) { items.Add(MessageItem.User(turn.User)); items.Add(MessageItem.Assistant(turn.Reply)); }
        items.Add(MessageItem.User(message));
        var reply = await Generate(items, cancellation).ConfigureAwait(false);
        if (reply is null) return null;
        turns.Add((message, reply));
        if (turns.Count > MaxTurns) turns.RemoveAt(0);
        return reply;
    }

    /// <summary>Forget the conversation.</summary>
    public void ClearChat() => turns.Clear();

    /// <summary>Answer from passages the reader may see. Null when nothing matches, or the reply cites no passage it was given.</summary>
    public async Task<LocalAnswer?> AskAsync(string question, IReadOnlyList<string> passages, CancellationToken cancellation = default)
    {
        var picked = Rank(question, passages);
        if (picked.Count == 0) return null;
        var prompt = new StringBuilder("Answer the question using only these passages. Keep every condition and negation. " +
            "End with the number of the passage you used, like [1]. If they do not answer it, reply only NOT FOUND.\n");
        for (int i = 0; i < picked.Count; i++) prompt.Append($"[{i + 1}] {passages[picked[i]]}\n");
        prompt.Append("Question: ").Append(question);
        var reply = await Generate(new[] { MessageItem.User(prompt.ToString()) }, cancellation).ConfigureAwait(false);
        if (reply is null || reply.Contains("NOT FOUND", StringComparison.OrdinalIgnoreCase)) return null;
        var cited = Regex.Matches(reply, @"\[(\d{1,2})\]").Select(m => int.Parse(m.Groups[1].Value)).Distinct().ToArray();
        if (cited.Length != 1 || cited[0] < 1 || cited[0] > picked.Count) return null;
        var index = picked[cited[0] - 1];
        return new LocalAnswer(Regex.Replace(reply, @"\s*\[\d{1,2}\]", "").Trim(), index, passages[index]);
    }

    /// <summary>Up to four passages sharing the most question words, best first.</summary>
    public static IReadOnlyList<int> Rank(string question, IReadOnlyList<string> passages)
    {
        var terms = Words(question).Where(w => !Common.Contains(w)).ToHashSet();
        return passages.Select((text, index) => (index, score: Words(text).ToHashSet().Count(terms.Contains)))
            .Where(p => p.score > 0).OrderByDescending(p => p.score).ThenBy(p => p.index).Take(4).Select(p => p.index).ToArray();
    }

    /// <summary>Sentences with a condition or a negative, such as "unless" or "not". Small models sometimes reverse these, so show them for checking.</summary>
    public static IReadOnlyList<string> FindSentencesToCheck(string text) =>
        Sentences(text).Where(s => Risky.IsMatch(s)).ToArray();

    /// <summary>The sentences to check that a summary seems to leave out, or repeats without their condition or negative. A word comparison, so it can miss mistakes and flag good summaries.</summary>
    public static IReadOnlyList<string> FindPossibleChanges(string text, string summary)
    {
        var lines = Sentences(summary).Select(s => (text: s, words: Content(s))).ToArray();
        return FindSentencesToCheck(text).Where(sentence =>
        {
            var words = Content(sentence);
            if (words.Count == 0) return true;
            var near = lines.Where(l => l.words.Count(words.Contains) * 2 >= words.Count).ToArray();
            return !near.Any(l => (!Condition.IsMatch(sentence) || Condition.IsMatch(l.text)) && (!Negative.IsMatch(sentence) || Negative.IsMatch(l.text)));
        }).ToArray();
    }

    /// <summary>Split at paragraphs, then sentences, then characters. No text is dropped.</summary>
    public static IReadOnlyList<string> Split(string text, int limit = PartCharacters)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(limit, 2);
        var parts = new List<string>();
        var rest = text.Trim();
        while (rest.Length > limit)
        {
            var window = rest[..limit];
            int cut = window.LastIndexOf("\n\n", StringComparison.Ordinal);
            if (cut < limit / 2) cut = Regex.Matches(window, @"[.!?](?=\s)").LastOrDefault()?.Index + 1 ?? 0;
            if (cut < limit / 2) cut = window.LastIndexOfAny(new[] { ' ', '\n', '\t' });
            if (cut < limit / 2) cut = char.IsHighSurrogate(window[^1]) ? limit - 1 : limit;
            parts.Add(rest[..cut].Trim());
            rest = rest[cut..].Trim();
        }
        if (rest.Length > 0) parts.Add(rest);
        return parts;
    }

    public async ValueTask DisposeAsync()
    {
        try
        {
            await UnloadAsync().ConfigureAwait(false);
            if (registered.Count == 0) return;
            // Leave no record behind for other apps that share this folder. The model files stay.
            var local = await manager.GetCatalogAsync(CatalogType.Local, CancellationToken.None).ConfigureAwait(false);
            foreach (var id in registered) await local.UnregisterModelAsync(id, CancellationToken.None).ConfigureAwait(false);
        }
        finally { manager.Dispose(); }
    }

    async Task UnloadAsync()
    {
        if (model is not { } old) return;
        model = null;
        await old.UnloadAsync(CancellationToken.None).ConfigureAwait(false);
    }

    async Task<string?> Generate(IEnumerable<MessageItem> messages, CancellationToken cancellation)
    {
        using var session = new ChatSession(model ?? throw new InvalidOperationException("Load a model first."));
        session.SetStreaming(true);
        using var request = new Request();
        foreach (var message in messages) request.AddItem(message);
        request.SetOptions(new RequestOptions { Search = new SearchOptions { MaxOutputTokens = MaxTokens, Temperature = 0f } });
        if (!(await session.PreflightRequestAsync(request, cancellation).ConfigureAwait(false)).Fits) return null;
        var draft = new StringBuilder();
        await using var stream = session.ProcessStreamingRequestAsync(request, cancellation);
        await foreach (var item in stream.ConfigureAwait(false))
            using (item)
                if (item is TextItem { Type: TextItemType.Default } part) draft.Append(part.Text);
        using var final = await stream.FinalResponse.ConfigureAwait(false);
        // A reply cut off at the token limit can drop a negation, so treat it as no reply.
        return final.FinishReason == FinishReason.Stop && draft.ToString().Trim() is { Length: > 0 } done ? done : null;
    }

    static IEnumerable<string> Sentences(string text) => Regex.Split(text, @"(?<=[.!?])\s+|\r?\n").Select(s => s.Trim()).Where(s => s.Length > 0);

    static HashSet<string> Content(string text) => Words(text).Where(w => w.Length > 1 && !Common.Contains(w) && !Risky.IsMatch(w)).ToHashSet();

    static IEnumerable<string> Words(string text) =>
        Regex.Matches(text.ToLowerInvariant(), @"[\p{L}\p{N}]+").Select(m => m.Value.Length > 3 && m.Value.EndsWith('s') ? m.Value[..^1] : m.Value);

    async Task<IModel?> Open(string id, CancellationToken cancellation)
    {
        if (opened.TryGetValue(id, out var item)) return item;
        item = await catalog.GetModelVariantAsync(id, cancellation).ConfigureAwait(false);
        // Offline, the SDK finds downloads through one saved list, which can leave out GPU and NPU models. Use the files instead.
        if (item is null && Downloads().FirstOrDefault(d => d.Id == id).Path is { } path)
        {
            var local = await manager.GetCatalogAsync(CatalogType.Local, cancellation).ConfigureAwait(false);
            item = await local.GetModelVariantAsync(id, cancellation).ConfigureAwait(false);
            if (item is null)
            {
                item = await local.RegisterModelAsync(path, id, new ModelInfoBuilder().SetStringProperty("task", "chat-completion"), cancellation).ConfigureAwait(false);
                registered.Add(id);
            }
        }
        if (item is not null) opened[id] = item;
        return item;
    }

    /// <summary>Finished downloads on disk. Models that name other hardware count only once it is set up.</summary>
    IEnumerable<(string Id, string Path)> Downloads()
    {
        if (!Directory.Exists(folder)) yield break;
        var options = new EnumerationOptions { RecurseSubdirectories = true, MaxRecursionDepth = 3, IgnoreInaccessible = true };
        foreach (var file in Directory.EnumerateFiles(folder, "inference_model.json", options)) // Written when a download finishes.
        {
            string? id = null;
            var path = Path.GetDirectoryName(file)!;
            try
            {
                var config = File.ReadAllText(Path.Combine(path, "genai_config.json"));
                if (!hardwareReady && NamesHardware.IsMatch(config)) continue;
                using var json = JsonDocument.Parse(File.ReadAllText(file));
                id = json.RootElement.GetProperty("Name").GetString();
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or InvalidOperationException or KeyNotFoundException) { }
            if (!string.IsNullOrWhiteSpace(id)) yield return (id!, path);
        }
    }

    static async Task<LocalModel> Describe(IModel item, CancellationToken cancellation)
    {
        var downloaded = await item.IsCachedAsync(cancellation).ConfigureAwait(false);
        var info = item.Info;
        return new LocalModel(item.Id, Text(info.License), Text(info.LicenseDescription), info.FileSizeMb, downloaded,
            downloaded ? await item.GetPathAsync(cancellation).ConfigureAwait(false) : null,
            info.Runtime?.DeviceType is DeviceType.CPU or DeviceType.GPU or DeviceType.NPU ? info.Runtime.DeviceType.ToString() : null);
    }

    static string? Text(string? value) => string.IsNullOrWhiteSpace(value) ? null : value;
}
