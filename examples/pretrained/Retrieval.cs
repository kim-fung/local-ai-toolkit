using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.ML.OnnxRuntime;

internal static class Retrieval
{
    const int Width = 384, Limit = 256;
    public const string TimingText = "How do I reset a forgotten password?";
    static readonly (string Id, string Text)[] Documents =
    [
        ("badge", "Report a missing building access card to security for a replacement badge."),
        ("expenses", "Submit itemized receipts for business travel reimbursement within thirty days."),
        ("login", "Choose forgot password on the sign in page to receive a reset link by email."),
        ("parking", "Electric vehicle charging stations are on the lower level of the parking garage."),
        ("print", "Open the rear printer cover and gently remove any jammed paper."),
        ("rooms", "Reserve a conference room by adding its calendar to your meeting invitation.")
    ];

    // Fixed before inference. Only Documents participate in the index.
    static readonly (string Expected, string Text)[] Queries =
    [
        ("login", TimingText),
        ("parking", "Where can I recharge my electric car?"),
        ("print", "Paper is stuck inside my printer. How can I clear it?"),
        ("expenses", "How do I get paid back for a work trip?"),
        ("rooms", "How can I book a meeting space?")
    ];

    static void Require(bool ok, string reason)
    {
        if (!ok) throw new InvalidOperationException(reason);
    }

    static Dictionary<string, int> Vocabulary(string[] lines)
    {
        Require(lines.Length == 30522 && lines[0] == "[PAD]" && lines[100] == "[UNK]" &&
            lines[101] == "[CLS]" && lines[102] == "[SEP]" && lines[103] == "[MASK]" &&
            lines[7592] == "hello" && lines[2088] == "world", "Unexpected uncased vocabulary.");
        var ids = new Dictionary<string, int>(StringComparer.Ordinal);
        for (int i = 0; i < lines.Length; i++)
            Require(!string.IsNullOrWhiteSpace(lines[i]) && ids.TryAdd(lines[i], i), "Invalid vocabulary entry.");
        // Independently looked up in the pinned vocab (zero-based), including rec + ##har + ##ge.
        Require(Encode(ids, TimingText).Ids.SequenceEqual(new long[] {101,2129,2079,1045,25141,1037,6404,20786,1029,102}), "Password token mismatch.");
        Require(Encode(ids, Queries[1].Text).Ids.SequenceEqual(new long[] {101,2073,2064,1045,28667,8167,3351,2026,3751,2482,1029,102}), "Car token mismatch.");
        return ids;
    }

    static IEnumerable<string> Basic(string text)
    {
        Require(text.Length is > 0 and <= 4096 && text.Any(char.IsAsciiLetterOrDigit), "Expected synthetic English text.");
        int start = 0;
        for (int i = 0; i <= text.Length; i++)
        {
            char c = i == text.Length ? ' ' : text[i];
            if (char.IsAsciiLetterOrDigit(c)) continue;
            Require(" .,?!'-".Contains(c), "Unsupported character or special token.");
            if (i > start) yield return text[start..i].ToLowerInvariant();
            if (c != ' ') yield return c.ToString();
            start = i + 1;
        }
    }

    static (long[] Ids, long[] Mask, long[] Types) Encode(Dictionary<string, int> vocabulary, string text)
    {
        var pieces = new List<long> { 101 };
        foreach (string word in Basic(text))
        {
            Require(word.Length <= 100, "WordPiece word too long.");
            int start = 0;
            while (start < word.Length)
            {
                int end = word.Length;
                int id;
                while (!vocabulary.TryGetValue((start == 0 ? "" : "##") + word[start..end], out id))
                    Require(--end > start, "Unknown WordPiece.");
                Require(id > 103 && pieces.Count < Limit - 1, "Reserved token or truncation required.");
                pieces.Add(id);
                start = end;
            }
        }
        pieces.Add(102);
        // Batch one, dynamic length, no padding; single segment A.
        return (pieces.ToArray(), Enumerable.Repeat(1L, pieces.Count).ToArray(), new long[pieces.Count]);
    }

    static float[] Pool(ReadOnlySpan<float> states, long[] mask)
    {
        Require(mask.Length is > 0 and <= Limit && states.Length == mask.Length * Width, "Invalid hidden state size.");
        var mean = new double[Width];
        int count = 0;
        for (int row = 0; row < mask.Length; row++)
        {
            Require(mask[row] is 0 or 1, "Invalid attention mask.");
            count += (int)mask[row];
            for (int j = 0; j < Width; j++)
            {
                float value = states[row * Width + j];
                Require(float.IsFinite(value), "Nonfinite token state.");
                if (mask[row] == 1) mean[j] += value;
            }
        }
        Require(count > 0, "Empty mask.");
        for (int j = 0; j < Width; j++) mean[j] /= count;
        double norm = Math.Sqrt(mean.Sum(x => x * x));
        Require(double.IsFinite(norm) && norm > 1e-12, "Degenerate sentence vector.");
        var vector = mean.Select(x => (float)(x / norm)).ToArray();
        Require(Math.Abs(Dot(vector, vector) - 1) < 1e-5, "Invalid normalized vector.");
        return vector;
    }

    static double Dot(float[] a, float[] b)
    {
        double score = 0;
        for (int j = 0; j < Width; j++) score += (double)a[j] * b[j];
        return score;
    }

    static void CheckSession(InferenceSession session)
    {
        var inputs = session.InputMetadata;
        Require(inputs.Count == 3 && session.OutputMetadata.Count == 1, "Unexpected graph ports.");
        foreach (var name in new[] { "input_ids", "attention_mask", "token_type_ids" })
            Require(inputs.TryGetValue(name, out var node) && node.IsTensor && node.ElementType == typeof(long) &&
                node.Dimensions is [-1, -1], "Expected dynamic Int64 token inputs.");
        Require(session.OutputMetadata.TryGetValue("last_hidden_state", out var output) && output.IsTensor &&
            output.ElementType == typeof(float) && output.Dimensions is [-1, -1, Width], "Unexpected hidden state metadata.");
    }

    static float[] Infer(InferenceSession session, Dictionary<string, int> vocabulary, string text)
    {
        var (ids, mask, types) = Encode(vocabulary, text);
        long[] shape = [1, ids.Length];
        using var tokens = OrtValue.CreateTensorValueFromMemory(ids, shape);
        using var attention = OrtValue.CreateTensorValueFromMemory(mask, shape);
        using var segments = OrtValue.CreateTensorValueFromMemory(types, shape);
        using var options = new RunOptions();
        using var results = session.Run(options, new Dictionary<string, OrtValue>
        {
            ["input_ids"] = tokens, ["attention_mask"] = attention, ["token_type_ids"] = segments
        }, ["last_hidden_state"]);
        var output = results.Single();
        Require(output.GetTensorTypeAndShape().Shape.SequenceEqual(new long[] { 1, ids.Length, Width }), "Unexpected result shape.");
        return Pool(output.GetTensorDataAsSpan<float>(), mask);
    }

    // Callers own the session and must keep it alive until every request settles.
    public static Func<string,float[]> Encoder(InferenceSession session, string[] vocabulary)
    {
        CheckSession(session);
        var ids = Vocabulary(vocabulary);
        return text => Infer(session, ids, text);
    }

    public static Func<float[]> TimingProbe(InferenceSession session, string[] vocabulary)
    {
        var encode = Encoder(session, vocabulary);
        return () => encode(TimingText);
    }

    public static void Compare(InferenceSession fp32, InferenceSession compact, string[] vocabulary)
    {
        CheckSession(fp32);
        CheckSession(compact);
        var ids = Vocabulary(vocabulary);
        var corpus = Documents.Select(d => d.Text).Concat(Queries.Select(q => q.Text)).ToArray();
        var a = corpus.Select(s => Infer(fp32, ids, s)).ToArray();
        var b = corpus.Select(s => Infer(compact, ids, s)).ToArray();
        double minCos = Enumerable.Range(0, corpus.Length).Min(i => Dot(a[i],b[i]));
        int agree = 0;
        double maxDelta = 0;
        for (int q = 0; q < Queries.Length; q++)
        {
            int row = Documents.Length + q;
            var scores = Documents.Select((d,i) => (d.Id, A:Dot(a[i],a[row]), B:Dot(b[i],b[row]))).ToArray();
            maxDelta = Math.Max(maxDelta, scores.Max(s => Math.Abs(s.A - s.B)));
            var left = scores.OrderByDescending(s => s.A).ThenBy(s => s.Id, StringComparer.Ordinal).ToArray();
            var right = scores.OrderByDescending(s => s.B).ThenBy(s => s.Id, StringComparer.Ordinal).ToArray();
            if (left[0].Id == right[0].Id) agree++;
            Console.WriteLine(FormattableString.Invariant($"expected={Queries[q].Expected} fp32={left[0].Id} compact={right[0].Id} margins={left[0].A-left[1].A:F6}/{right[0].B-right[1].B:F6}"));
        }
        Console.WriteLine(FormattableString.Invariant($"vectors={a.Length} minCosine={minCos:F6} pairs={Documents.Length*Queries.Length} maxDelta={maxDelta:F6} top1Agreement={agree}/{Queries.Length}"));
        Console.WriteLine("Descriptive comparison only. Rebuild the index and requalify before changing exports.");
    }

    static HashSet<string> Terms(string text) => Basic(text).Where(t => char.IsAsciiLetterOrDigit(t[0])).ToHashSet(StringComparer.Ordinal);

    static string[] Rank(HashSet<string> allowed, Func<int, double> score)
    {
        return Enumerable.Range(0, Documents.Length).Where(i => allowed.Contains(Documents[i].Id))
            .Select(i => (Documents[i].Id, Score: score(i)))
            .OrderByDescending(d => d.Score).ThenBy(d => d.Id, StringComparer.Ordinal).Select(d => d.Id).ToArray();
    }

    static string[] Lexical(HashSet<string> allowed, string text)
    {
        var query = Terms(text);
        return Rank(allowed, i => Terms(Documents[i].Text).Count(query.Contains));
    }

    public static void Run(InferenceSession session, string[] vocabulary)
    {
        SelfTest();
        CheckSession(session);
        var ids = Vocabulary(vocabulary);
        var index = Documents.Select(d => Infer(session, ids, d.Text)).ToArray();
        var allowed = Documents.Select(d => d.Id).ToHashSet(StringComparer.Ordinal);
        int hits = 0, baseline = 0;
        foreach (var (expected, text) in Queries)
        {
            var query = Infer(session, ids, text);
            double Score(int i) => Dot(query, index[i]);
            var ranked = Rank(allowed, Score);
            var lexical = Lexical(allowed, text);
            if (ranked[0] == expected) hits++;
            if (lexical[0] == expected) baseline++;
            Console.WriteLine($"expected={expected} semantic={ranked[0]} lexical={lexical[0]}");

            // Keep the stale vectors; change authorization before scoring either path.
            var remaining = new HashSet<string>(allowed, StringComparer.Ordinal);
            Require(remaining.Remove(expected), "Unknown label.");
            Require(Rank(remaining, Score).SequenceEqual(ranked.Where(id => id != expected)), "Semantic revocation failed.");
            // Roll back to lexical search with current permissions, never the prior allowlist.
            Require(Lexical(remaining, text).SequenceEqual(lexical.Where(id => id != expected)), "Lexical rollback failed.");
        }
        Console.WriteLine($"Synthetic top-1: semantic={hits}/{Queries.Length} lexical={baseline}/{Queries.Length}");
        Require(hits == Queries.Length, "Synthetic top-1 mismatch.");
    }

    public static void Search(InferenceSession session, string[] vocabulary, string text)
    {
        CheckSession(session);
        var ids = Vocabulary(vocabulary);
        var query = Infer(session, ids, text);
        Console.WriteLine("Closest fictional notices; a high rank does not guarantee relevance.");
        var hits = Documents.Select(d => (d.Id, d.Text, Score: Dot(query, Infer(session,ids,d.Text))))
            .OrderByDescending(h => h.Score).ThenBy(h => h.Id, StringComparer.Ordinal).Take(3);
        foreach (var hit in hits)
            Console.WriteLine(FormattableString.Invariant($"{hit.Id} cosine={hit.Score:F4} {hit.Text}"));
    }

    static void Reject(Action action)
    {
        try { action(); }
        catch (InvalidOperationException) { return; }
        throw new InvalidOperationException("Expected fixture rejection.");
    }

    public static void SelfTest()
    {
        var toy = new Dictionary<string, int>(StringComparer.Ordinal)
        {
            ["a"] = 104, ["ab"] = 105, ["##c"] = 106, ["!"] = 107, ["##bc"] = 108
        };
        var (ids, mask, types) = Encode(toy, "  ABC! a");
        Require(ids.SequenceEqual(new long[] { 101, 105, 106, 107, 104, 102 }) && mask.Length == ids.Length &&
            types.Length == ids.Length && mask.All(x => x == 1) && types.All(x => x == 0), "Tokenizer mismatch.");
        string full = string.Join(" ", Enumerable.Repeat("a", Limit - 2));
        Require(Encode(toy, full).Ids.Length == Limit, "Token boundary mismatch.");
        foreach (string bad in new[] { "", "  ", "a\n", "á", "[CLS]", "a[SEP]", "abd", new string('a', 101), full + " a" })
            Reject(() => Encode(toy, bad));
        Reject(() => Vocabulary([]));

        float[] states = new float[3 * Width];
        states[0] = 3; states[Width + 1] = 4; states[2 * Width] = 100;
        var vector = Pool(states, [1, 1, 0]);
        Require(vector.Length == Width && vector[0] == 0.6f && vector[1] == 0.8f, "Masked pooling mismatch.");
        Reject(() => Pool(states, [0, 0, 0]));
        Reject(() => Pool(states, [1, 2, 0]));
        Reject(() => Pool(states, [1]));
        Reject(() => Pool(new float[Width], [1]));
        states[0] = float.NaN;
        Reject(() => Pool(states, [1, 1, 0]));
        Require(Rank([], _ => throw new InvalidOperationException()).Length == 0, "Denied document scored.");
        Require(Rank(["rooms"], i => Documents[i].Id == "rooms" ? 1 : throw new InvalidOperationException()).Single() == "rooms", "Denied row scored.");
        var allowed = Documents.Select(d => d.Id).ToHashSet(StringComparer.Ordinal);
        string[] winners = ["login", "parking", "print", "badge", "rooms"];
        Require(Queries.Select(q => Lexical(allowed, q.Text).First()).SequenceEqual(winners), "Lexical baseline mismatch.");
        allowed.Remove("login");
        Require(!Lexical(allowed, TimingText).Contains("login"), "Rollback restored access.");
        Require(Lexical(["rooms", "badge"], "printer").SequenceEqual(new[] { "badge", "rooms" }), "Tie order mismatch.");
    }
}
