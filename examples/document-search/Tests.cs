using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text.Json;

static class Tests
{
    static void Require(bool ok)
    {
        if (!ok) throw new InvalidOperationException();
    }
    static void Reject(Action call)
    {
        try { call(); }
        catch (InvalidDataException) { return; }
        throw new InvalidOperationException();
    }

    public static void Lifecycle(Store store, string contract, Func<string,float[]> encode, string lexical)
    {
        int width = encode == null ? 0 : 384;
        Reject(() => store.Read(contract + "-different", width));
        store.Change("update", "Cedar-01");
        Reject(() => store.Read(contract, width));
        store.Change("delete", "Pine-10");
        store.Change("revoke", "Z-copy");
        Reject(() => store.Change("update", "Birch-00"));
        Reject(() => store.Read(contract, width));
        void Check(Row[] rows, Func<string,float[]> encoder)
        {
            Require(rows.Length == 236 && rows.All(r => r.Source.Id is not ("Birch-00" or "Z-copy" or "Pine-10")));
            Require(rows.Count(r => r.Source.Id == "Cedar-01" && r.Source.Revision == 2) == 2);
            foreach (var rank in Search.Rank(rows, "Birch temporary entry badge", encoder))
                Require(rank.Hits.Length == 118 && rank.Hits.All(h => h.Source.Id != "Birch-00"));
        }
        Require(store.Build(contract, encode) == new BuildCounts(234, 2));
        Check(store.Read(contract, width), encode);
        store.Build(lexical, null);
        Check(store.Read(lexical, 0), null);
        if (encode != null) Reject(() => store.Read(contract, width));
        Console.WriteLine("PASS: incompatible and stale snapshots rejected, update, delete, duplicate revocation, lexical rollback");
    }

    static void Incremental(Store store, string root)
    {
        int calls = 0;
        float[] Encode(string text)
        {
            calls++;
            var vector = new float[384];
            vector[text.Sum(ch => (int)ch) % vector.Length] = 1;
            return vector;
        }
        void Build(string model, int reused, int built)
        {
            calls = 0;
            Require(store.Build(model, Encode) == new BuildCounts(reused, built) && calls == built);
            Require(store.Read(model, 384).Length == reused + built);
        }
        Build("fixture-a", 0, 236);
        Build("fixture-a", 236, 0);
        store.Change("update", "Oak-02");
        Build("fixture-a", 234, 2);
        store.Change("delete", "Oak-03");
        Build("fixture-a", 234, 0);
        store.Change("revoke", "Oak-04");
        Reject(() => store.Read("fixture-a", 384));
        Build("fixture-a", 232, 0);
        var incremental = store.Read("fixture-a", 384);
        Require(incremental.All(r => r.Source.Id is not ("Oak-03" or "Oak-04")));
        Build("fixture-b", 0, 232);
        Require(Store.Hash(incremental) == Store.Hash(store.Read("fixture-b", 384)));

        // Even with a valid checksum, reject all reuse if any one row or schema is wrong.
        string path = Path.Combine(root, "index.bin");
        void Damage(Func<Snapshot,Snapshot> edit)
        {
            var snapshot = JsonSerializer.Deserialize<Snapshot>(File.ReadAllBytes(path)[32..]);
            var bytes = JsonSerializer.SerializeToUtf8Bytes(edit(snapshot));
            File.WriteAllBytes(path, SHA256.HashData(bytes).Concat(bytes).ToArray());
            Reject(() => store.Read("fixture-b", 384));
            Build("fixture-b", 0, 232);
        }
        Damage(s => s with { Schema = -1 });
        Damage(s => { s.Rows[0] = s.Rows[1]; return s; });
        Damage(s => { s.Rows[^1] = s.Rows[^1] with { Vector = null }; return s; });
        File.WriteAllBytes(path, new byte[64]);
        Build("fixture-b", 0, 232);
        Console.WriteLine("PASS: exact encoder calls, incremental equivalence, model revision, schema and corruption fallback");
    }

    static void MetricRegression()
    {
        // Reverse input order; D01 has two chunks. Exact, partial, then ordinal zero-score ties.
        Row[] rows = Enumerable.Range(1, 11).Reverse().Select(i =>
            new Row(new Chunk($"D{i:D2}", 1, 0, i == 2 ? "red blue" : "green"), []))
            .Append(new Row(new Chunk("D01", 1, 1, "red"), [])).ToArray();
        var hits = Search.Rank(rows, "red", null).Single().Hits;
        Require(hits.Length == 11 && hits[0].Source.Part == 1 && hits[0].Score == 1 &&
            hits[1].Source.Id == "D02" && Math.Abs(hits[1].Score - .7071067811865476) < 1e-12);
        // Positive ranks 1, 2, 6, 11; fourth probe abstains, fifth is an accepted negative.
        Probe[] probes = [new("D01", "red"), new("D02", "red"), new("D06", "red"), new("D11", "absent"),
            new(null, "blue"), new(null, "orange")];
        var m = Search.Measure(rows, null, probes).Single();
        Require(m.Positives == 4 && m.Negatives == 2 && m.Recall1 == .25 && m.Recall5 == .5 && m.Recall10 == .75);
        Require(Math.Abs(m.Mrr - 29d / 66) < 1e-12 && m.CorrectAccepted == 1 && m.Misses.SequenceEqual([2,3,4]));
        Require(m.Floor == .25 && m.Abstentions.SequenceEqual([4]) && m.FalseAccepts.SequenceEqual([5]));
        Console.WriteLine("PASS: hand-calculated document ranks, recalls, MRR, abstention and false accepts");
    }

    public static void Run(Store store, string root, string lexical)
    {
        MetricRegression();
        var probes = Fixtures.HeldOut();
        var docs = Fixtures.Generate();
        Require(docs.Length == 121 && probes.DistinctBy(p => p.Text).Count() == 72 && probes.Count(p => p.Expected != null) == 60);
        Require(probes.All(p => (p.Expected == null || docs.Count(d => d.Id == p.Expected) == 1) && docs.All(d => !d.Text.Contains(p.Text))));
        store.Build(lexical, null);
        var rows = store.Read(lexical, 0);
        Require(rows.Length == 240 && rows[1].Source.Text == "Birch campus. Bring photo identification.");
        var empty = Search.Rank(rows, "xyz", null).Single();
        Require(!empty.Accepted && empty.Hits[0].Source.Id == "Birch-00" && empty.Hits.Length == 120);
        Require(Search.Rank(rows, "Bring photo identification", null).Single().Accepted);
        Require(!Search.Rank([], "Birch", null).Single().Accepted);
        Reject(() => Search.Check([float.NaN], 1));
        Reject(() => Search.Check([0], 1));
        Reject(() => Search.Check([1], 384));
        Search.Evaluate(rows, null);
        Lifecycle(store, lexical, null, lexical);
        Incremental(store, root);
        File.WriteAllBytes(Path.Combine(root,"index.bin"), new byte[64]);
        Reject(() => store.Read(lexical, 0));
        File.WriteAllBytes(Path.Combine(root,"catalog.bin"), []);
        Reject(() => store.Build(lexical, null));
        Console.WriteLine("PASS: fixtures, chunking, ties, abstention, vector checks, corrupt index and catalog");
    }
}
