using System;
using System.Collections.Generic;
using System.Linq;

static class LineSearch
{
    public static Passage[] Find(Source source, string query) => Find(new[] {source},query);

    public static Passage[] Find(IEnumerable<Source> sources, string query)
    {
        var terms = query.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)
            .Distinct(StringComparer.OrdinalIgnoreCase).ToArray();
        return sources.SelectMany(source => Matches(source, terms)).OrderByDescending(hit => hit.Score)
            .Take(10).Select(hit => hit.Quote).ToArray();
    }

    // Rank complete lines. Only trim the displayed quote, never the search input.
    static IEnumerable<(int Score, Passage Quote)> Matches(Source source, string[] terms)
    {
        int offset = 0, line = 0;
        foreach (var row in source.Text.Split('\n'))
        {
            line++;
            int score = 0, first = row.Length, length = 0;
            foreach (var term in terms)
            {
                int index = row.IndexOf(term, StringComparison.OrdinalIgnoreCase);
                if (index < 0) continue;
                score++;
                if (index < first || (index == first && term.Length > length))
                    (first, length) = (index, term.Length);
            }
            if (score > 0)
            {
                const int width = 220; // Query input is capped at 160 UTF-16 units.
                int start = Math.Clamp(first - (width-length)/2, 0, Math.Max(0,row.Length-width));
                int end = Math.Min(row.Length,start+width);
                if (char.IsLowSurrogate(row[start])) start++;
                if (end<row.Length && char.IsLowSurrogate(row[end])) end--;
                yield return (score, new Passage(source,line,offset+start,row[start..end]));
            }
            offset += row.Length+1;
        }
    }
}
