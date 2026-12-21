using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

record Chunk(string Id, int Revision, int Part, string Text);
record Row(Chunk Source, float[] Vector);
record Hit(Chunk Source, double Score);
record Ranking(string Method, double Floor, Hit[] Hits)
{
    public bool Accepted => Hits.Length > 0 && Hits[0].Score >= Floor;
}
record Metrics(string Method, double Floor, int Positives, int Negatives, double Recall1, double Recall5,
    double Recall10, double Mrr, int CorrectAccepted, int[] Misses, int[] Abstentions, int[] FalseAccepts);

static class Search
{
    public static Chunk[] Split(IEnumerable<Document> docs) => docs.SelectMany(doc =>
    {
        var sentences = doc.Text.Split('.', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
        // Repeat the site heading for each sentence. Never merge across documents.
        return sentences.Skip(1).Select((body, i) => new Chunk(doc.Id, doc.Revision, i, $"{sentences[0]}. {body}."));
    }).ToArray();

    static HashSet<string> Terms(string text) => text.ToLowerInvariant()
        .Split(" .,?!'-".ToCharArray(), StringSplitOptions.RemoveEmptyEntries).ToHashSet(StringComparer.Ordinal);

    static double Dot(float[] a, float[] b)
    {
        double score = 0;
        for (int i = 0; i < a.Length; ++i) score += (double)a[i] * b[i];
        return score;
    }

    public static void Check(float[] vector, int width)
    {
        if (vector == null || vector.Length != width || width > 0 && !(Math.Abs(Dot(vector, vector) - 1) < 1e-5))
            throw new InvalidDataException();
    }

    public static Ranking[] Rank(Row[] rows, string text, Func<string,float[]> encode)
    {
        var terms = Terms(text);
        var query = encode?.Invoke(text);
        if (query != null) Check(query, 384);
        var scores = rows.Select(row =>
        {
            var words = Terms(row.Source.Text);
            double overlap = words.Count(terms.Contains) / Math.Sqrt(words.Count * terms.Count);
            double cosine = query == null ? 0 : Dot(query, row.Vector);
            return (row.Source, overlap, cosine);
        }).ToArray();

        Ranking Order(string name, double floor, Func<double,double,double> score) => new(name, floor,
            scores.Select(s => new Hit(s.Source, score(s.overlap, s.cosine)))
                .OrderByDescending(h => h.Score).ThenBy(h => h.Source.Id, StringComparer.Ordinal)
                .ThenBy(h => h.Source.Part).DistinctBy(h => h.Source.Id).ToArray());
        var lexical = Order("lexical", Fixtures.LexicalFloor, (l, s) => l);
        return query == null ? [lexical] : [lexical,
            Order("semantic", Fixtures.SemanticFloor, (l, s) => s),
            Order("hybrid", Fixtures.HybridFloor, (l, s) => (l + s) / 2)];
    }

    public static IEnumerable<Metrics> Measure(Row[] rows, Func<string,float[]> encode, Probe[] probes)
    {
        var results = probes.SelectMany((p, i) => Rank(rows, p.Text, encode).Select(r =>
            (Probe: i + 1, r.Method, r.Floor, r.Accepted, Negative: p.Expected == null,
             Rank: Array.FindIndex(r.Hits, h => h.Source.Id == p.Expected) + 1))).ToArray();
        foreach (var group in results.GroupBy(x => x.Method))
        {
            var pos = group.Where(x => !x.Negative).ToArray();
            var neg = group.Where(x => x.Negative).ToArray();
            double Recall(int k) => pos.Count(x => x.Rank > 0 && x.Rank <= k) / (double)pos.Length;
            double mrr = pos.Average(x => x.Rank == 0 ? 0 : 1d / x.Rank);
            yield return new Metrics(group.Key, group.First().Floor, pos.Length, neg.Length, Recall(1), Recall(5),
                Recall(10), mrr, pos.Count(x => x.Accepted && x.Rank == 1),
                pos.Where(x => x.Rank != 1).Select(x => x.Probe).ToArray(),
                pos.Where(x => !x.Accepted).Select(x => x.Probe).ToArray(),
                neg.Where(x => x.Accepted).Select(x => x.Probe).ToArray());
        }
    }

    public static void Evaluate(Row[] rows, Func<string,float[]> encode)
    {
        foreach (var m in Measure(rows, encode, Fixtures.HeldOut()))
        {
            Console.WriteLine(FormattableString.Invariant($"{m.Method} positives={m.Positives} recall@1={m.Recall1:F4} recall@5={m.Recall5:F4} recall@10={m.Recall10:F4} MRR={m.Mrr:F4} floor={m.Floor:F2} positiveAbstentions={m.Abstentions.Length} acceptedCorrect@1={m.CorrectAccepted} negativeFalseAccepts={m.FalseAccepts.Length}/{m.Negatives}"));
            Console.WriteLine($"{m.Method} top1MissProbes=[{string.Join(',', m.Misses)}] abstainedPositiveProbes=[{string.Join(',', m.Abstentions)}] falseAcceptProbes=[{string.Join(',', m.FalseAccepts)}]");
        }
    }
}
