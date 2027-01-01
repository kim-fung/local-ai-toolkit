/*
MIT License

Copyright (c) 2026 Local AI Toolkit contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

#nullable enable
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace Lait.Integration
{
    /// <summary>
    /// What to compare by hand after a model writes a summary. Changed lists sentences from the original that seem changed
    /// or left out. New lists summary lines with a number, day or month the original does not have. Others lists the
    /// remaining original sentences with a condition or a negative.
    /// </summary>
    public sealed record SummaryReview(IReadOnlyList<string> Changed, IReadOnlyList<string> New, IReadOnlyList<string> Others);

    /// <summary>
    /// Points at likely mistakes in a summary by comparing words. English only. It cannot tell whether a summary is right:
    /// it misses swapped names, for example, and can flag a good summary. No model and no network.
    /// </summary>
    public static class SummaryCheck
    {
        const RegexOptions Options = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
        const string If = @"\b(if|provided|providing|permitting|depends?|depending|as long as)\b", Unless = @"\b(unless|except|apart from|other than)\b",
            Until = @"\b(until|till)\b", Only = @"\b(only|just|solely)\b", Instead = @"\b(otherwise|instead)\b",
            Not = @"\b(not|no|nobody|none|nothing|never|neither|nor|without|cannot|\w+n['\u2019]t)\b",
            // A summary can say "refused" or "unchanged" where the original said "not".
            Negative = Not + @"|\b(un\w+ed|reject\w*|refus\w*|declin\w*)\b";
        static readonly Regex Risky = new($"{If}|{Unless}|{Until}|{Only}|{Instead}|{Not}", Options);
        static readonly Regex Numbers = new(@"(?<![\w.])\p{Sc}?(\d[\d,.:]*)(?:st|nd|rd|th)?\s?(am|pm|a\.m\.|p\.m\.)?(?![a-z])", Options);
        static readonly string[] Words = "zero one two three four five six seven eight nine ten eleven twelve".Split(' ');
        static readonly Regex Dates = new(@"\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday|january|february|march|april|may|june|july|august|september|october|november|december)\b", Options);
        static readonly HashSet<string> Common = new(("a an and any are as at be been by can could did do does for from had has have he her his how i in is it its " +
            "me my of on or our she should so that the their there they this to us was we were what when where which who whose why will with would you your").Split(' '));

        /// <summary>Sentences with a condition or a negative, such as "unless" or "not". Small models sometimes reverse these.</summary>
        public static IReadOnlyList<string> SentencesToCheck(string text) => Sentences(text).Where(s => Risky.IsMatch(s)).ToArray();

        /// <summary>Where the condition and negative words are in a sentence, for example to highlight them.</summary>
        public static IReadOnlyList<(int Start, int Length)> RiskyWords(string sentence) => Risky.Matches(sentence).Select(m => (m.Index, m.Length)).ToArray();

        public static SummaryReview Compare(string text, string summary)
        {
            var lines = Sentences(summary).Select(s => (Text: s, Words: Content(s))).ToArray();
            var risky = SentencesToCheck(text);
            var changed = risky.Where(sentence =>
            {
                var words = Content(sentence);
                return words.Count == 0 || !lines.Any(l => l.Words.Count(words.Contains) * 2 >= words.Count && KeepsMeaning(sentence, l.Text));
            }).ToArray();
            var known = Facts(text);
            var added = lines.Select(l => l.Text).Where(l => Facts(l).Any(f => !known.Contains(f))).ToArray();
            return new(changed, added, risky.Except(changed).ToArray());
        }

        /// <summary>The same comparison as lines to print beside a summary. Always ends with what the check cannot do.</summary>
        public static IReadOnlyList<string> Describe(string text, string summary)
        {
            var review = Compare(text, summary);
            var lines = new List<string>();
            void Add(string title, IReadOnlyList<string> items) { if (items.Count > 0) { lines.Add(title); lines.AddRange(items.Select(i => "  " + i)); } }
            if (summary.Length >= text.Length * 0.95) lines.Add("This is not shorter than your text. The model may have copied it, so try another model.");
            Add("These may be changed or missing in the summary:", review.Changed);
            Add("These have a number or date your text does not have:", review.New);
            Add("Also compare these with the summary yourself:", review.Others);
            lines.Add("This only compares words, in English. It misses mistakes such as swapped names.");
            return lines;
        }

        static bool KeepsMeaning(string sentence, string line)
        {
            bool Has(string text, string pattern) => Regex.IsMatch(text, pattern, Options);
            bool unless = Has(sentence, Unless), negative = Has(sentence, Negative);
            // "Unless it rains" and "if it does not rain" mean the same. "Unless" and "if" do not.
            if (unless && !Has(line, Unless) && !(Has(line, If) && Has(line, Negative))) return false;
            if (Has(sentence, If) && !Has(line, If) && !(Has(line, Unless) && negative)) return false;
            if (Has(sentence, Until) && !Has(line, Until)) return false;
            if (Has(sentence, Only) && !Has(line, Only)) return false;
            if (Has(sentence, Instead) && !Has(line, Risky.ToString())) return false;
            return !negative || Has(line, Negative) || Has(line, Unless);
        }

        // Numbers, days and months. "3 pm" is kept as both "3" and "3pm", so leaving out "pm" is fine and changing it is not.
        static HashSet<string> Facts(string text)
        {
            var found = new HashSet<string>(StringComparer.Ordinal);
            foreach (Match m in Numbers.Matches(text))
            {
                var number = m.Groups[1].Value.TrimEnd('.', ',', ':').Replace(",", "").Replace(':', '.');
                if (decimal.TryParse(number, NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out var value)) number = value.ToString("0.####", CultureInfo.InvariantCulture);
                found.Add(number);
                if (m.Groups[2].Success) found.Add(number + m.Groups[2].Value.Replace(".", "").ToLowerInvariant());
            }
            foreach (Match m in Regex.Matches(text, @"\b[a-z]+\b", Options))
                if (Array.IndexOf(Words, m.Value.ToLowerInvariant()) is > 1 and var n) found.Add(n.ToString(CultureInfo.InvariantCulture));
            // "May" is a month only with a capital letter inside a sentence, or next to a number.
            foreach (Match m in Dates.Matches(text))
                if (!m.Value.Equals("may", StringComparison.OrdinalIgnoreCase) && !m.Value.Equals("march", StringComparison.OrdinalIgnoreCase) || Regex.IsMatch(text, $@"\d(st|nd|rd|th)?\s+{m.Value}\b|\b{m.Value}\s+\d", Options))
                    found.Add(m.Value.ToLowerInvariant());
            return found;
        }

        static IEnumerable<string> Sentences(string text) => Regex.Split(text, @"(?<=[.!?])\s+|\s*\r?\n\s*").Select(s => s.Trim()).Where(s => s.Length > 0);

        static HashSet<string> Content(string text) =>
            Regex.Matches(text.ToLowerInvariant(), @"[\p{L}\p{N}]+").Select(m => m.Value.Length > 3 && m.Value.EndsWith('s') ? m.Value[..^1] : m.Value)
                .Where(w => w.Length > 1 && !Common.Contains(w) && !Risky.IsMatch(w)).ToHashSet();
    }
}
