using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text.Json;

record Entry(string Id, int Revision, string Access);
record Catalog(string Corpus, Entry[] Entries);
record Snapshot(int Schema, string Contract, Catalog IndexedCatalog, Row[] Rows);
record BuildCounts(int Reused, int Built);

// One writer or reader at a time. The catalog is authoritative even if indexing fails.
sealed class Store(string root) : IDisposable
{
    const int Schema = 2;
    readonly FileStream lease = File.Open(Path.Combine(root, "lease"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
    public void Dispose() => lease.Dispose();
    static readonly Document[] All = Fixtures.Generate();
    static readonly Document[] Unique = All.DistinctBy(d => d.Text).ToArray();
    static readonly Catalog Initial = new(Hash(All), Unique.Select(d => new Entry(d.Id, 1, "allowed")).ToArray());
    public static string Hash<T>(T value) => Convert.ToHexString(SHA256.HashData(JsonSerializer.SerializeToUtf8Bytes(value)));
    string FileName(string name) => Path.Combine(root, name + ".bin");

    void Save<T>(string name, T value, bool replace = true)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(value);
        var temp = Path.Combine(root, Guid.NewGuid().ToString("N"));
        using (var file = File.Open(temp, FileMode.CreateNew, FileAccess.Write, FileShare.None))
        {
            file.Write(SHA256.HashData(bytes));
            file.Write(bytes);
            file.Flush(true);
        }
        File.Move(temp, FileName(name), replace);
    }

    T Load<T>(string name)
    {
        using var file = File.OpenRead(FileName(name));
        if (file.Length is < 33 or > 4000000) throw new InvalidDataException();
        byte[] digest = new byte[32], bytes = new byte[file.Length - 32];
        file.ReadExactly(digest);
        file.ReadExactly(bytes);
        if (!SHA256.HashData(bytes).SequenceEqual(digest)) throw new InvalidDataException();
        var value = JsonSerializer.Deserialize<T>(bytes);
        // Only accept the exact schema emitted by Save, including required zero-valued fields.
        if (value == null || !bytes.SequenceEqual(JsonSerializer.SerializeToUtf8Bytes(value)))
            throw new InvalidDataException();
        return value;
    }

    public void Initialize() => Save("catalog", Initial, false);

    Catalog Current() => Validate(Load<Catalog>("catalog"));

    static Catalog Validate(Catalog c)
    {
        if (c?.Corpus != Initial.Corpus || c.Entries?.Length != Unique.Length || c.Entries.Where((e,i) =>
            e?.Id != Unique[i].Id || e.Revision is < 1 or > 2 || e.Access is not ("allowed" or "deleted" or "revoked")).Any())
            throw new InvalidDataException();
        return c;
    }

    public void Change(string action, string id)
    {
        var c = Current();
        // A duplicate shares the canonical document's policy and lifecycle.
        string text = All.Single(d => d.Id == id).Text;
        int i = Array.FindIndex(Unique, d => d.Text == text);
        var old = c.Entries[i];
        if (old.Access != "allowed") throw new InvalidDataException();
        c.Entries[i] = action switch {
            "update" when old.Revision == 1 => old with { Revision = 2 },
            "delete" => old with { Access = "deleted" },
            "revoke" => old with { Access = "revoked" },
            _ => throw new InvalidDataException()
        };
        Save("catalog", c);
    }

    static Chunk[] Allowed(Catalog c) => Search.Split(Unique.Zip(c.Entries)
        .Where(pair => pair.Second.Access == "allowed")
        .Select(pair => pair.Second.Revision == 1 ? pair.First : pair.First with {
            Revision = 2, Text = $"{pair.First.Text.Split('.')[0]}. Service {pair.First.Id} has moved. Contact the central office."
        }));

    Snapshot ValidatedSnapshot(string contract, int width)
    {
        var index = Load<Snapshot>("index");
        if (index.Schema != Schema || index.Contract != contract || index.Rows == null ||
            !index.Rows.Select(r => r?.Source).SequenceEqual(Allowed(Validate(index.IndexedCatalog))))
            throw new InvalidDataException();
        foreach (var row in index.Rows) Search.Check(row.Vector, width);
        return index;
    }

    public BuildCounts Build(string contract, Func<string,float[]> encode)
    {
        var current = Current(); // A bad authoritative catalog must never trigger fallback.
        var allowed = Allowed(current);
        int width = encode == null ? 0 : 384;
        Row[] previous;
        try { previous = ValidatedSnapshot(contract, width).Rows; }
        catch (Exception ex) when (ex is FileNotFoundException or InvalidDataException or JsonException or EndOfStreamException)
        {
            previous = [];
        }

        // Chunk record equality covers ID, revision, sentence position and exact text.
        var cache = previous.ToDictionary(row => row.Source);
        int reused = 0;
        var rows = allowed.Select(chunk =>
        {
            if (cache.TryGetValue(chunk, out var row))
            {
                reused++;
                return row;
            }
            var vector = encode == null ? [] : encode(chunk.Text);
            Search.Check(vector, width);
            return new Row(chunk, vector);
        }).ToArray();
        Save("index", new Snapshot(Schema, contract, current, rows));
        return new BuildCounts(reused, rows.Length - reused);
    }

    public Row[] Read(string contract, int width)
    {
        var c = Current();
        var index = ValidatedSnapshot(contract, width);
        if (!index.IndexedCatalog.Entries.SequenceEqual(c.Entries)) throw new InvalidDataException();
        return index.Rows;
    }
}
