using System;
using System.Collections.Generic;
using System.Linq;

record Candidate(string Id, double Lexical, double Semantic);
record Scores(Probe Query, Candidate[] Items);
record Result(Probe Query, string Winner, int Rank, double Top, double Gap);
record Gate(double Threshold, double Margin)
{
    public bool Accept(Result r) => r.Top >= Threshold && r.Gap >= Margin;
}
record Counts(int Correct, int Wrong, int Hard, int Ambiguous, int Rejected, int Total)
{
    public int Errors => Wrong + Hard + Ambiguous;
    public int Accepted => Correct + Errors;
    public double Precision => (double)Correct / Accepted;
    public double Coverage => (double)Accepted / Total;
    public bool Qualified => Precision >= .90 && Coverage >= .40 && Hard + Ambiguous <= 2;
}

static class Quality
{
    static HashSet<string> Words(string text) => text.ToLowerInvariant()
        .Split(" .,?!'-".ToCharArray(), StringSplitOptions.RemoveEmptyEntries).ToHashSet(StringComparer.Ordinal);

    static double Dot(float[] a, float[] b)
    {
        double sum = 0;
        for (int i = 0; i < a.Length; i++) sum += (double)a[i] * b[i];
        return sum;
    }

    static Result[] Rank(Scores[] data, double weight) => data.Select(row =>
    {
        var order = row.Items.Select(c => (c.Id, Score: weight * c.Semantic + (1 - weight) * c.Lexical))
            .OrderByDescending(c => c.Score).ThenBy(c => c.Id, StringComparer.Ordinal).ToArray();
        int rank = Array.FindIndex(order, c => c.Id == row.Query.Expected) + 1;
        if (rank == 0 && row.Query.Expected != null) throw new InvalidOperationException("Missing target");
        return new Result(row.Query, order[0].Id, rank, order[0].Score, order[0].Score - order[1].Score);
    }).ToArray();

    static double Mrr(Result[] rows) => rows.Where(r => r.Rank > 0).Average(r => 1.0 / r.Rank);
    static double Fit(Scores[] train) => new[] { .25, .50, .75 }
        .OrderByDescending(w => Mrr(Rank(train, w))).ThenBy(w => w).First();

    static Counts Measure(Result[] rows, Gate gate)
    {
        var accepted = rows.Where(gate.Accept).ToArray();
        int hard = accepted.Count(r => r.Query.Id.EndsWith("-hard", StringComparison.Ordinal));
        return new Counts(accepted.Count(r => r.Rank == 1), accepted.Count(r => r.Rank > 1), hard,
            accepted.Count(r => r.Rank == 0) - hard, rows.Count(r => r.Rank > 0 && !gate.Accept(r)), rows.Length);
    }

    static Gate Calibrate(Result[] cal, bool margin)
    {
        double[] gaps = margin ? [.005, .01, .02, .04, .08, .16] : [0];
        return (from floor in Enumerable.Range(0, 21).Select(i => i / 20.0).Append(1.10)
                from gap in gaps
                let gate = new Gate(floor, gap)
                let c = Measure(cal, gate)
                orderby c.Correct - 4 * c.Errors descending, c.Errors, floor, gap
                select gate).First();
    }

    static void Print(FormattableString text) => Console.WriteLine(FormattableString.Invariant(text));

    public static void Run(Func<string, float[]> encode)
    {
        var index = Fixtures.Documents().Select(d => (d.Id, Terms: Words(d.Text), Vector: encode(d.Text))).ToArray();
        Scores[] Score(string split) => Fixtures.Queries(split).Select(q =>
        {
            var words = Words(q.Text);
            var vector = encode(q.Text);
            return new Scores(q, index.Select(d => new Candidate(d.Id,
                d.Terms.Count(words.Contains) / Math.Sqrt(d.Terms.Count * words.Count), Dot(vector, d.Vector))).ToArray());
        }).ToArray();

        double hybrid = Fit(Score("train"));
        var cal = Score("cal");
        (string Name, double Weight)[] methods = [("lexical", 0), ("semantic", 1), ("hybrid", hybrid)];
        var plans = methods.Select(m =>
        {
            var ranked = Rank(cal, m.Weight);
            return (m.Name, m.Weight, Floor: Calibrate(ranked, false), Both: Calibrate(ranked, true));
        }).ToArray();
        var eval = Score("eval");
        foreach (var plan in plans)
        {
            var rows = Rank(eval, plan.Weight);
            int Hits(int k) => rows.Count(r => r.Rank > 0 && r.Rank <= k);
            Print($"{plan.Name} w={plan.Weight:F2} hits@1/3/5={Hits(1)}/{Hits(3)}/{Hits(5)} of 64 MRR={Mrr(rows):F5}");
            foreach (var r in rows.Where(r => r.Rank > 1))
                Print($"  miss={r.Query.Id} target={r.Query.Expected} rank={r.Rank} winner={r.Winner} top={r.Top:F5} gap={r.Gap:F5}");
            foreach (var (policy, gate) in new[] { ("always", new Gate(-2, 0)), ("threshold", plan.Floor), ("both", plan.Both) })
            {
                var c = Measure(rows, gate);
                Print($"  {policy} T={gate.Threshold:F2} M={gate.Margin:F3} correct={c.Correct} wrong={c.Wrong} FA(hard/amb)={c.Hard}/{c.Ambiguous} FR={c.Rejected} precision={c.Precision:F4} coverage={c.Coverage:F4}");
                var errors = rows.Where(r => gate.Accept(r) ? r.Rank != 1 : r.Rank > 0)
                    .Select(r => gate.Accept(r) ? $"{r.Query.Id}->{r.Winner}" : $"{r.Query.Id}->reject");
                Console.WriteLine("    errors: " + string.Join(" ", errors));
            }
            if (plan.Name == "hybrid") Console.WriteLine(Measure(rows, plan.Both).Qualified ? "QUALIFIED" : "NOT QUALIFIED");
        }
    }

    public static void Test()
    {
        static void Check(bool ok) { if (!ok) throw new InvalidOperationException("Quality test failed"); }
        var ids = Fixtures.Documents().Select(d => d.Id).ToHashSet();
        Check(ids.Count == 320);
        var intents = new HashSet<string>();
        var texts = new HashSet<string>();
        foreach (var split in new[] { "train", "cal", "eval" })
        {
            var probes = Fixtures.Queries(split);
            Check(probes.Length == (split == "eval" ? 96 : 48));
            Check(probes.All(p => texts.Add(p.Text) && (p.Expected == null || ids.Contains(p.Expected))));
            foreach (var group in probes.GroupBy(p => p.Id.Split('-')[0]))
            {
                Check(intents.Add(group.Key) && group.Count() == 6);
                Check(group.Where(p => p.Expected != null).Select(p => p.Expected).Distinct().Count() == 4);
                Check(group.Single(p => p.Id == group.Key + "-hard").Expected == null);
                Check(group.Single(p => p.Id == group.Key + "-amb").Expected == null);
            }
        }
        Candidate[] items = [new("b", .5, .25), new("a", .5, .75)];
        Scores[] sample = [new(new("x", "a", ""), items), new(new("y", "b", ""), items)];
        var tied = Rank(sample, 0);
        Check(tied[0].Winner == "a" && tied[0].Gap == 0 && Mrr(tied) == .75 && Fit(sample) == .25);
        var pair = Rank(sample, 1);
        var hard = new Result(new("x-hard", null, ""), "a", 0, .5, .25);
        var amb = hard with { Query = new("x-amb", null, ""), Gap = 0 };
        Result[] toy = [..pair, hard, amb, tied[0]];
        var c = Measure(toy, new(.5, .25));
        Check(c == new Counts(1, 1, 1, 0, 1, 5) && c.Precision == 1d/3 && c.Coverage == .6);
        Check(Measure(toy, new(0, 0)).Ambiguous == 1 && double.IsNaN(Measure(toy, new(1.1, 0)).Precision));
        Check(Calibrate([pair[0], hard], false) == new Gate(.55, 0));
        Check(Calibrate([pair[0], amb], true) == new Gate(0, .005));
        Check(!c.Qualified && new Counts(18, 0, 1, 1, 0, 50).Qualified);
    }
}
