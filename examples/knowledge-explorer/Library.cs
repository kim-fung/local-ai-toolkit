using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;

sealed record Source(string Path, string Text)
{
    public string Name => System.IO.Path.GetFileName(Path);
    public override string ToString() => Name;

    public static Source Read(string file)
    {
        if (file.Length < 4 || !char.IsAsciiLetter(file[0]) || file[1..3] != ":\\" ||
            file[3..].Contains(':') || file.Contains('/') || new DriveInfo(file[..3]).DriveType != DriveType.Fixed ||
            System.IO.Path.GetExtension(file).ToLowerInvariant() is not (".md" or ".txt"))
            throw new InvalidDataException();
        var at = file[..3];
        foreach (var part in file[3..].Split('\\'))
        {
            if (part.Length == 0 || part.EndsWith('.') || part.EndsWith(' ')) throw new InvalidDataException();
            at = System.IO.Path.Combine(at, part);
            if ((File.GetAttributes(at) & (FileAttributes.ReparsePoint | FileAttributes.Offline)) != 0)
                throw new InvalidDataException();
        }
        using var input = File.OpenRead(file);
        if (input.Length is 0 or > 262144) throw new InvalidDataException();
        var bytes = new byte[input.Length];
        input.ReadExactly(bytes);
        var text = new UTF8Encoding(false, true).GetString(bytes).TrimStart('\uFEFF').ReplaceLineEndings("\n");
        if (string.IsNullOrWhiteSpace(text) || text.Contains('\0')) throw new InvalidDataException();
        return new(file, text);
    }

    public IEnumerable<Passage> Passages()
    {
        int offset = 0, line = 0;
        foreach (var row in Text.Split('\n'))
        {
            line++;
            for (int start = 0; start < row.Length;)
            {
                var end = Math.Min(start + 220, row.Length);
                if (end < row.Length)
                {
                    int space = row.LastIndexOf(' ', end, 110);
                    if (space > start) end = space;
                    if (char.IsLowSurrogate(row[end])) end--;
                }
                var part = row[start..end];
                if (!string.IsNullOrWhiteSpace(part)) yield return new(this, line, offset + start, part);
                start = end;
            }
            offset += row.Length + 1;
        }
    }
}

sealed record Passage(Source Source, int Line, int Offset, string Text)
{
    public string Citation => $"{Source.Name}  ·  line {Line}";
    public static Passage[] Keywords(Passage[] passages, string query)
    {
        var terms = query.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)
            .Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
        return passages.Select(p => (p, count: terms.Count(t => p.Text.Contains(t, StringComparison.OrdinalIgnoreCase))))
            .Where(x => x.count > 0).OrderByDescending(x => x.count).Select(x => x.p).ToArray();
    }
}

sealed class Library(string name)
{
    public List<Source> Sources { get; } = [];
    public override string ToString() => name;
    public void Import(string file)
    {
        var source = Source.Read(file);
        int i = Sources.FindIndex(s => s.Path.Equals(file, StringComparison.OrdinalIgnoreCase));
        if (i >= 0) Sources[i] = source;
        else if (Sources.Count < 16) Sources.Add(source);
        else throw new InvalidOperationException("Remove a source first. Each knowledge base holds 16 files.");
    }
}
