using System;
using System.Collections.Generic;
using System.Linq;

public static class PrivateNotes
{
    // Generation and review share one reader. Keep type-ahead in this session only.
    public sealed class Commands
    {
        private readonly Queue<string> ready = new();
        private string partial = "";

        public void Poll(Func<ConsoleKeyInfo?> next)
        {
            // A long paste must not hold the decoder inside its token callback.
            for (int i = 0; i < 64 && next() is ConsoleKeyInfo key; i++)
            {
                if (key.Key == ConsoleKey.Escape) throw new OperationCanceledException();
                if (key.Key == ConsoleKey.Enter)
                {
                    ready.Enqueue(partial);
                    partial = "";
                }
                else if (key.Key == ConsoleKey.Backspace)
                {
                    if (partial.Length > 0) partial = partial[..^1];
                }
                else if (!char.IsControl(key.KeyChar)) partial += key.KeyChar;
            }
        }

        public string Read(Func<string> readLine)
        {
            if (ready.Count > 0)
            {
                var line = ready.Dequeue();
                Console.WriteLine(line);
                return line;
            }
            if (partial.Length == 0) return readLine();
            var prefix = partial;
            partial = "";
            Console.Write(prefix);
            var suffix = readLine();
            return suffix == null ? null : prefix + suffix;
        }
    }

    private sealed class Row
    {
        public string Id, Text;
        public string Label = "Unclassified";
    }

    private static bool ReadSource(List<Row> rows, string source)
    {
        for (int i = 1; i <= 8; )
        {
            Console.Write($"{source}{i}> ");
            var line = Console.ReadLine();
            if (line == null || line.Length == 0) return true;
            if (line == "/quit") return false;
            if (line.Length > 240 || string.IsNullOrWhiteSpace(line) || line.Any(c => c < ' ' || c > '~'))
            {
                Console.WriteLine("Not added. Enter 1-240 printable ASCII characters.");
                continue;
            }
            rows.Add(new Row { Id = source + i++, Text = line });
        }
        return true;
    }

    private static void Show(List<Row> rows)
    {
        Console.WriteLine("\nDraft | Check labels against the originals");
        foreach (var heading in new[] { "Decisions", "Unresolved questions", "Other", "Unclassified" })
        {
            var group = rows.Where(r => r.Label == heading).ToList();
            if (group.Count == 0 && (heading == "Other" || heading == "Unclassified")) continue;
            Console.WriteLine(heading);
            if (group.Count == 0) Console.WriteLine("  No answer from these notes.");
            foreach (var row in group) Console.WriteLine($"  [{row.Id}] {row.Text}");
        }
    }

    private static void Compare(List<Row> rows)
    {
        Console.WriteLine("\nOriginals | Exact matches only. Check differences yourself.");
        foreach (var row in rows)
        {
            var matches = rows.Where(r => r.Id[0] != row.Id[0] && r.Text == row.Text).Select(r => r.Id);
            string also = string.Join(", ", matches);
            Console.WriteLine($"  [{row.Id}] {row.Text}" + (also == "" ? "" : $"  (= {also})"));
        }
    }

    public static void Review(Func<string, string> classify, bool demo, Commands commands = null)
    {
        Console.WriteLine("Private notes | " + (classify == null ? "Manual" : "Local Qwen") +
            " | No app history. Terminal scrollback may remain.");
        var rows = new List<Row>();
        if (demo)
        {
            rows.Add(new Row { Id = "A1", Text = "The team approved the north trail." });
            rows.Add(new Row { Id = "A2", Text = "Who will order the signs?" });
            rows.Add(new Row { Id = "B1", Text = rows[0].Text });
            rows.Add(new Row { Id = "B2", Text = "The meeting lasted ten minutes." });
        }
        else
        {
            Console.WriteLine("Enter one fact per line (ASCII, 240 characters, 8 per source).\nBlank ends a source. Leave B blank to skip comparison. /quit exits.");
            if (!ReadSource(rows, "A")) return;
            if (rows.Count == 0) { Console.WriteLine("No answer: no notes entered."); return; }
            if (!ReadSource(rows, "B")) return;
        }
        Compare(rows);
        if (classify != null)
        {
            Console.WriteLine(demo ? "\nSuggested labels" : "\nSuggested labels | Esc stops generation. Commands wait for review.");
            foreach (var row in rows)
            {
                try
                {
                    row.Label = classify(row.Text).ToUpperInvariant() switch
                    {
                        "DECISION" => "Decisions", "OPEN" => "Unresolved questions",
                        "OTHER" => "Other", _ => "Unclassified"
                    };
                }
                catch (OperationCanceledException) { Console.WriteLine("Stopped. Continue manually."); break; }
                catch (Exception) { Console.WriteLine("No answer. Shorten this line or label it manually."); }
                Console.WriteLine($"  [{row.Id}] {row.Label}");
            }
        }
        Show(rows);
        while (!demo)
        {
            Console.Write("\nLabel e.g. A1 d (decision), q (question), o (other), u (clear)\ncompare | draft | quit > ");
            var command = (commands == null ? Console.ReadLine() : commands.Read(Console.ReadLine))?.Trim().ToUpperInvariant();
            if (command == null || command == "QUIT") return;
            if (command == "COMPARE") { Compare(rows); continue; }
            if (command == "DRAFT") { Show(rows); continue; }
            var parts = command.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            var row = parts.Length == 2 ? rows.Find(r => r.Id == parts[0]) : null;
            string label = row == null ? null : parts[1] switch
            {
                "D" => "Decisions", "Q" => "Unresolved questions", "O" => "Other", "U" => "Unclassified", _ => null
            };
            if (label == null) { Console.WriteLine("No change. Check the line ID and label."); continue; }
            row.Label = label;
            Show(rows);
        }
    }
}
