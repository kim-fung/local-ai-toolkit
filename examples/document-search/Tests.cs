using System;
using System.IO;
using System.Linq;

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
        store.Build(contract, encode);
        Check(store.Read(contract, width), encode);
        store.Build(lexical, null);
        Check(store.Read(lexical, 0), null);
        if (encode != null) Reject(() => store.Read(contract, width));
        Console.WriteLine("PASS: incompatible and stale snapshots rejected, update, delete, duplicate revocation, lexical rollback");
    }

    public static void Run(Store store, string root, string lexical)
    {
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
        File.WriteAllBytes(Path.Combine(root,"index.bin"), new byte[64]);
        Reject(() => store.Read(lexical, 0));
        File.WriteAllBytes(Path.Combine(root,"catalog.bin"), []);
        Reject(() => store.Build(lexical, null));
        Console.WriteLine("PASS: fixtures, chunking, ties, abstention, vector checks, corrupt index and catalog");
    }
}
