using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Windows.Security.Cryptography;
using Windows.Security.Cryptography.DataProtection;

namespace Desk;

sealed record Entry(int Line, int Start, string Text, string[] Terms, byte[]? Vector);
sealed record Document(Source File, Entry[] Entries)
{
    public bool Current()
    {
        try { return Source.Read(File.Path) == File; }
        catch { return false; }
    }
}

sealed record Shelf(string Name, Document[] Files, string[] History)
{
    public Shelf Remember(string q) => this with { History = History.Prepend(q).Distinct().Take(10).ToArray() };
    public Shelf Remove(int i) => this with { Files = Files.Where((_, n) => i != n).ToArray(), History = [] };

    public Shelf Import(string path)
    {
        var source = Source.Read(path);
        var index = Array.FindIndex(Files, d => StringComparer.OrdinalIgnoreCase.Equals(d.File.Path, path));
        if (Files.Any(d => d.File.Text == source.Text))
            throw new Notice("Duplicate text. Nothing changed. Remove the old copy first to replace it.");
        if (index < 0 && Files.Length >= 16) throw new Notice("Remove a file first. Each library holds 16 files.");
        var reuse = index < 0 ? [] : Files[index].Entries.GroupBy(e => e.Text).ToDictionary(g => g.Key, g => g.First());
        var rows = source.Passages().Take(257).Select(p => reuse.TryGetValue(p.Text, out var cached)
            ? cached with { Line = p.Line, Start = p.Offset }
            : new Entry(p.Line, p.Offset, p.Text, Terms(p.Text), null)).ToArray();
        var docs = Files.ToList();
        if (index < 0) docs.Add(new(source, rows)); else docs[index] = new(source, rows);
        if (docs.Sum(d => d.Entries.Length) > 256) throw new Notice("Too much text. Keep each library within 256 short passages.");
        return this with { Files = docs.ToArray(), History = [] };
    }

    static string[] Terms(string text) => Regex.Matches(text.ToLowerInvariant(), @"[\p{L}\p{N}]+")
        .Select(m => m.Value == "starts" ? "start" : m.Value).Where(t => !Stop.Contains(t)).Distinct().ToArray();
    static readonly HashSet<string> Stop = new("a an the of to in on is are was were for does do where when what how which who can i my at and".Split());

    public void RequireCurrent()
    {
        if (Files.Any(d => !d.Current()))
            throw new Notice("File changed or missing. Update or remove it before searching.");
    }

    public async Task<(Shelf, Hit[])> Search(string question, bool hybrid, CancellationToken ct)
    {
        var terms = Terms(question);
        if (terms.Length == 0) throw new Notice("Include a subject in your question.");
        // Never rank a readable subset: even a temporary omission can hide a conflict.
        RequireCurrent();
        var docs = Files.ToArray();
        byte[] query = [];
        if (hybrid && docs.Length > 0)
        {
            var missing = docs.SelectMany(d => d.Entries).Where(e => e.Vector == null)
                .Select(e => e.Text).Prepend(question).Distinct().ToArray();
            Dictionary<string, byte[]> vectors = [];
            foreach (var batch in missing.Chunk(28))
            {
                var json = await Semantic.Run("encode-answer.ps1", JsonSerializer.Serialize(batch), TimeSpan.FromSeconds(60), ct);
                var result = JsonSerializer.Deserialize<byte[][]>(json);
                if (result == null || result.Length != batch.Length || result.Any(v => v.Length is not (0 or 384)))
                    throw new InvalidDataException();
                foreach (var (key, value) in batch.Zip(result)) vectors.Add(key, value);
            }
            query = vectors[question];
            if (query.Length == 0) throw new Notice("MiniLM needs a short English question. Try keywords instead.");
            for (int i = 0; i < docs.Length; i++)
                docs[i] = docs[i] with { Entries = docs[i].Entries.Select(e => e.Vector != null ? e :
                    e with { Vector = vectors[e.Text] }).ToArray() };
        }
        RequireCurrent();
        var hits = (from doc in docs from row in doc.Entries
                    let words = (double)terms.Intersect(row.Terms).Count() / terms.Length
                    let meaning = query.Zip(row.Vector ?? [], (x,y) => (x-128)*(y-128)).Sum() / (127.0*127)
                    where words > 0 || meaning >= .34
                    orderby words * .55 + meaning * .45 descending
                    select new Hit(doc, row, words, meaning)).ToArray();
        return (this with { Files = docs }, hits);
    }
}

sealed record Hit(Document Doc, Entry Row, double Words, double Meaning)
{
    // A conservative extractive grammar: never turn an arbitrary retrieved line into an answer.
    public bool Supports(string q)
    {
        var end = Row.Start + Row.Text.Length;
        if (Words < 1 || Row.Start > 0 && Doc.File.Text[Row.Start-1] != '\n' ||
            end < Doc.File.Text.Length && Doc.File.Text[end] != '\n') return false;
        const RegexOptions flags = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant | RegexOptions.NonBacktracking;
        var match = Regex.Match(q, @"^(?:where is ([a-z0-9 -]+)|when does ([a-z0-9 -]+) start|what is ([a-z0-9 -]+))\?$", flags);
        if (!match.Success) return false;
        int kind = match.Groups[1].Success ? 1 : match.Groups[2].Success ? 2 : 3;
        var prefix = match.Groups[kind].Value + (kind == 2 ? " starts " : " is ");
        if (!Row.Text.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) return false;
        var pattern = kind switch {
            1 => @"^in ([a-z]+ Hall|Room [1-9][0-9]{0,3})\.$",
            2 => @"^at (noon|midnight|([01][0-9]|2[0-3]):[0-5][0-9])\.$",
            _ => @"^[a-z0-9][a-z0-9 -]{0,75}\.$" };
        return Regex.IsMatch(Row.Text[prefix.Length..], pattern, flags);
    }
}

sealed class Notice(string message) : Exception(message);

sealed class Vault(string root)
{
    string FileName => Path.Combine(root, "libraries.v1");
    public async Task<Shelf[]> Load()
    {
        if (!File.Exists(FileName)) return [];
        var cipher = CryptographicBuffer.CreateFromByteArray(File.ReadAllBytes(FileName));
        var clear = await new DataProtectionProvider().UnprotectAsync(cipher);
        CryptographicBuffer.CopyToByteArray(clear, out var bytes);
        return JsonSerializer.Deserialize<Shelf[]>(bytes) ?? throw new InvalidDataException();
    }

    public async Task Save(Shelf[] shelves)
    {
        if (shelves.Length == 0) { File.Delete(FileName); return; }
        var clear = CryptographicBuffer.CreateFromByteArray(JsonSerializer.SerializeToUtf8Bytes(shelves));
        var cipher = await new DataProtectionProvider("LOCAL=user").ProtectAsync(clear);
        CryptographicBuffer.CopyToByteArray(cipher, out var bytes);
        Directory.CreateDirectory(root);
        string pending = FileName + ".pending";
        try
        {
            File.WriteAllBytes(pending, bytes);
            File.Move(pending, FileName, true);
        }
        finally { File.Delete(pending); }
    }
}
