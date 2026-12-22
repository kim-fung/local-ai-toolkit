using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;

namespace Desk;

static class Minutes
{
    public static readonly string[] Sections = ["Summary", "Decisions", "Unresolved", "Actions"];
    public static string[] Extract(string text)
    {
        var groups = Sections.Select(_ => new List<string>()).ToArray();
        string previous = "";
        int number = 0;
        foreach (string raw in text.ReplaceLineEndings("\n").Split('\n'))
        {
            number++;
            if (string.IsNullOrWhiteSpace(raw)) continue;
            var match = Regex.Match(raw.Trim(), @"^(\[[0-9]{2}:[0-5][0-9]:[0-5][0-9]\])\s+(.+)$");
            string stamp = match.Groups[1].Value;
            if (!match.Success || string.CompareOrdinal(stamp, previous) < 0)
                throw new InvalidDataException($"Line {number}: use [hh:mm:ss] followed by text, in time order.");
            previous = stamp;
            foreach (var sentence in Regex.Split(match.Groups[2].Value, @"(?<=[.?!])\s+"))
            {
                string entry = stamp + " " + sentence;
                bool Has(string pattern) => Regex.IsMatch(sentence, pattern, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
                if (groups[0].Count < 2) groups[0].Add(entry);
                if (Has(@"\?|\b(unresolved|pending|open question)\b")) groups[2].Add(entry);
                else if (Has(@"\b(decision|decided|agreed|approved)\b")) groups[1].Add(entry);
                else if (Has(@"\b(action|todo|will|follow up|need to)\b")) groups[3].Add(entry);
            }
        }
        if (previous == "") throw new InvalidDataException("Enter a timestamped line to create notes.");
        return groups.Select(g => g.Count == 0 ? "No matches" : string.Join("\n", g)).ToArray();
    }

    public static string Import(string directory, string name)
    {
        if (!Regex.IsMatch(name, @"\A[a-zA-Z0-9_-]{1,64}\.txt\z") ||
            Regex.IsMatch(name, @"^(?i:con|nul|aux|prn|com[0-9]|lpt[0-9])\."))
            throw new InvalidDataException("Use a .txt filename with letters, digits, underscores or hyphens.");
        string path = Path.Combine(directory, name);
        if (File.GetAttributes(path).HasFlag(FileAttributes.ReparsePoint)) throw new IOException();
        using var input = File.OpenRead(path);
        if (input.Length > 32000) throw new InvalidDataException("Choose a transcript of 32,000 bytes or less.");
        using var reader = new StreamReader(input, new UTF8Encoding(false, true), false);
        var text = reader.ReadToEnd().TrimStart('\uFEFF');
        if (text.Contains('\0')) throw new InvalidDataException("Use plain UTF-8 text.");
        Extract(text);
        return text;
    }

    public static string Export(string directory, string text)
    {
        var notes = Extract(text);
        var md = new StringBuilder("# Meeting notes\n\nExtractive draft. Verify against the transcript.\n");
        void Section(string heading, string body)
        {
            md.Append($"\n## {heading}\n\n");
            foreach (string line in body.ReplaceLineEndings("\n").Split('\n')) md.AppendLine("    " + line);
        }
        for (int i = 0; i < notes.Length; i++) Section(Sections[i], notes[i]);
        Section("Transcript", text);
        var name = $"notes-{DateTime.Now:yyyyMMdd-HHmmss-fff}.md";
        using var file = new FileStream(Path.Combine(directory, name), FileMode.CreateNew);
        using var writer = new StreamWriter(file);
        writer.Write(md);
        return name;
    }
}
