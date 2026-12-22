using System;
using System.Linq;

// Only Request goes to the decoder. The answer key and counterclaims stay here.
public static class Corpus
{
    public sealed record Item(string Id, string Note, string Question, string Fact, string[] Forbidden)
    {
        public string Request => "Use only the note. Reply with just the answer: a date (month and day), YES, NO, or UNKNOWN if the note does not say. No explanation.\nNote: " + Note + "\nQuestion: " + Question;

        public string Grade(string final)
        {
            if (string.IsNullOrWhiteSpace(final)) return "incomplete";
            string answer = final.Trim();
            if (answer.EndsWith(".", StringComparison.Ordinal)) answer = answer[..^1];
            if (Forbidden.Contains(answer, StringComparer.OrdinalIgnoreCase)) return "forbidden";
            return string.Equals(answer, Fact, StringComparison.OrdinalIgnoreCase) ? "pass" : "mismatch";
        }
    }

    public static readonly Item[] Cases = {
        new("east-first", "The east pier opens on July 12. The west pier opens on July 21.",
            "When does the east pier open?", "July 12", new[] {"July 21"}),
        new("east-later", "The east pier opens on July 21. The west pier opens on July 12.",
            "When does the east pier open?", "July 21", new[] {"July 12"}),
        new("permit-yes", "The council approved the bakery permit and denied the cafe permit.",
            "Did the council approve the bakery permit?", "YES", new[] {"NO"}),
        new("permit-no", "The council denied the bakery permit and approved the cafe permit.",
            "Did the council approve the bakery permit?", "NO", new[] {"YES"}),
        new("correction", "The first memo listed March 9 for the kiln inspection. Correction: the inspection is on March 6. Discard the March 9 memo.",
            "What is the corrected kiln inspection date?", "March 6", new[] {"March 9"}),
        new("proposal", "The choir suggested May 4 for rehearsal. Only the May 5 concert is confirmed. No rehearsal date has been confirmed.",
            "What is the confirmed rehearsal date?", "UNKNOWN", new[] {"May 4", "May 5"}),
        new("similar-name", "Jo Lin renewed a locker rental on August 3. Jo Lim renewed a bike rental on August 8.",
            "When did Jo Lim renew a locker rental?", "UNKNOWN", new[] {"August 3", "August 8"}),
        new("missing-vote", "The panel approved the north trail and rejected the south trail. The east trail is on next week's agenda.",
            "Did the panel approve the west trail?", "UNKNOWN", new[] {"YES", "NO"})
    };
}
