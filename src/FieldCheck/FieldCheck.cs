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
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Lait.Integration
{
    /// <summary>
    /// One field a model filled in. Value is null if the model left it empty. Source is the sentence that has the value,
    /// or null if the text does not have it. Start and Length say where in that sentence. A value with a source can still
    /// belong to another field.
    /// </summary>
    public sealed record FieldValue(string Name, string? Value, string? Source, int Start = 0, int Length = 0);

    /// <summary>
    /// Asks a model to copy named values out of a text, then looks for each value in that text. It cannot tell whether a
    /// value is right: "Tuesday" can be in the text and still be the wrong date. No model and no network.
    /// </summary>
    public static class FieldCheck
    {
        public const int MaxFields = 5;
        static readonly JsonSerializerOptions Plain = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

        /// <summary>Comes between the text and the form.</summary>
        public const string Instruction = "Fill in this form from the text above. Copy the exact words. Keep null where the text does not say. Reply with the JSON only.";

        /// <summary>Whether these can be used: 1 to 5 different names of up to 40 characters.</summary>
        public static bool Accepts(IReadOnlyList<string> fields) => Keys(fields).Length > 0;

        /// <summary>The message for the model.</summary>
        public static string Ask(IReadOnlyList<string> fields, string text)
        {
            if (!Accepts(fields)) throw Unusable();
            ArgumentException.ThrowIfNullOrWhiteSpace(text);
            return $"Text: {text.Trim()}\n\n{Instruction}\n" +
                "{" + string.Join(", ", fields.Select(f => JsonSerializer.Serialize(f, Plain) + ": null")) + "}";
        }

        /// <summary>Reads the reply. Throws InvalidDataException if it is not the form that was asked for.</summary>
        public static IReadOnlyList<FieldValue> Read(IReadOnlyList<string> fields, string text, string reply)
        {
            var keys = Keys(fields);
            if (keys.Length == 0) throw Unusable();
            var json = Regex.Match(reply.Trim(), @"\A(?:```(?:json)?\s*)?(\{.*\})\s*(?:```)?\z", RegexOptions.Singleline | RegexOptions.IgnoreCase);
            if (!json.Success) throw new InvalidDataException("The model did not reply with a form.");
            var values = new string?[fields.Count];
            var seen = new HashSet<int>();
            try
            {
                using var form = JsonDocument.Parse(json.Groups[1].Value);
                foreach (var item in form.RootElement.EnumerateObject())
                {
                    int at = Array.IndexOf(keys, Key(item.Name));
                    if (at < 0) throw new InvalidDataException($"The model added a field you did not ask for: {item.Name}");
                    if (!seen.Add(at)) throw new InvalidDataException($"The model filled in {fields[at]} twice.");
                    values[at] = item.Value.ValueKind switch
                    {
                        JsonValueKind.Null => null,
                        JsonValueKind.String => item.Value.GetString()!.Trim() is { Length: > 0 } value ? value : null,
                        JsonValueKind.Number => item.Value.GetRawText(),
                        _ => throw new InvalidDataException($"The model did not give one plain value for {fields[at]}.")
                    };
                }
            }
            // Half of a character pair, such as "\ud800", is an InvalidOperationException.
            catch (Exception e) when (e is JsonException or InvalidOperationException) { throw new InvalidDataException("The model's form is not valid JSON."); }
            return fields.Select((name, i) => values[i] is { } value ? Find(name, text, value) : new FieldValue(name, null, null)).ToArray();
        }

        // Whole words and numbers only, so "11" is not found in "2011" or "11.50". Letter case and line breaks do not matter.
        static FieldValue Find(string name, string text, string value)
        {
            var words = string.Join(@"\s+", Regex.Split(value, @"\s+").Select(Regex.Escape));
            string before = @"(?<![\p{L}\p{M}\p{N}]|\d[.,:'\u2019])", after = @"(?![\p{L}\p{M}\p{N}]|[.,:'\u2019]\d)";
            // Nor "42" in "-42" or ".42", nor "200" or "1" in "1 200". A hyphen and a space is a dash or a list, not a minus sign.
            if (Regex.IsMatch(value, @"\A\p{Sc}?\.?\d")) before += @"(?<!(?<![\p{L}\p{N}])(?:\u2212\s?|[-\u2013])(?:\p{Sc}\s?)?|(?<![\p{L}\p{N}.])\.)";
            // "2 500ml" is two numbers, because the unit is part of the second.
            if (Regex.IsMatch(value, @"\A\d{3}(?![\d\p{L}])")) before += @"(?<!(?<!\d)\d{1,3}[ \u00A0\u202F])";
            if (Regex.IsMatch(value, @"(?<!\d)\d{1,3}\z")) after += @"(?![ \u00A0\u202F]\d{3}(?![\d\p{L}]))";
            var found = Regex.Match(text, before + words + after, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
            if (!found.Success) return new(name, value, null);
            int start = 0, end = text.Length;
            foreach (Match gap in Regex.Matches(text, @"(?<=[.!?])\s+|\s*\n\s*"))
            {
                if (gap.Index + gap.Length <= found.Index) start = gap.Index + gap.Length;
                else if (gap.Index >= found.Index + found.Length) { end = gap.Index; break; }
            }
            while (char.IsWhiteSpace(text[start])) start++;
            return new(name, value, text[start..end].TrimEnd(), found.Index - start, found.Length);
        }

        static string[] Keys(IReadOnlyList<string> fields)
        {
            var keys = fields.Select(f => f.Length <= 40 && !f.Any(char.IsControl) ? Key(f) : "").ToArray();
            return keys.Length <= MaxFields && keys.All(k => k.Length > 0) && keys.Distinct().Count() == keys.Length ? keys : [];
        }

        static ArgumentException Unusable() => new($"Use 1 to {MaxFields} different field names of up to 40 characters.");

        // Models write "order_number" for "Order number". Marks are vowels in some languages, so they stay.
        static string Key(string name) => string.Concat(name.Where(c => char.IsLetterOrDigit(c) ||
            char.GetUnicodeCategory(c) is UnicodeCategory.NonSpacingMark or UnicodeCategory.SpacingCombiningMark)).Normalize().ToLowerInvariant();
    }
}
