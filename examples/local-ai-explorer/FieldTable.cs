#nullable enable
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using Lait.Integration;

namespace Desk;

// One text with the values a person expects. Null is not checked. Empty means the text does not say. Row counts from the first one pasted.
public sealed record FieldExample(int Row,string Text,string?[] Expected);

// Cells pasted from a spreadsheet: the texts, then a column for each field. The first row has the names. No model and no network.
public sealed record FieldTable(string[] Fields,FieldExample[] Rows,int Skipped)
{
    public const int MaxTexts = 20;
    static readonly string[] Nothing = ["-","\u2013","\u2014"];

    // Letter case and spaces do not matter. Anything else does, so "14 May" and "May 14" are different.
    public static bool Same(string expected,string? value) => Plain(expected)==Plain(value ?? "");
    static string Plain(string text) => string.Join(' ',text.Split((char[]?)null,StringSplitOptions.RemoveEmptyEntries)).Normalize().ToUpperInvariant();

    // Throws InvalidDataException with what to change.
    public static FieldTable Read(string pasted,int maxCharacters)
    {
        var rows = Cells(pasted).Select((cells,i)=>(Number: i+1,Cells: cells)).Where(r=>r.Cells.Any(c=>c.Length>0)).ToArray();
        var head = rows.Length==0 ? [] : rows[0].Cells;
        int width = head.FindLastIndex(c=>c.Length>0)+1;
        if (width<2) throw new InvalidDataException("Paste at least two columns: your texts, then one for each field. The first row has the names.");
        var fields = head.GetRange(1,width-1).ToArray();
        if (Array.IndexOf(fields,"") is >= 0 and var unnamed) throw new InvalidDataException($"Column {unnamed+2} has no name in the first row.");
        if (fields.Any(f=>f.IndexOfAny([',',';','\n'])>=0)) throw new InvalidDataException("Field names cannot have commas, semicolons or line breaks.");
        if (!FieldCheck.Accepts(fields)) throw new InvalidDataException($"The first row needs up to {FieldCheck.MaxFields} different field names of up to 40 characters.");
        // Without names, the first example would be lost. Its values are usually in its text, and names have no digits or sentences.
        if (head[0].Length>20 && head[0].Any(c=>char.IsDigit(c) || ".!?,:;\n".Contains(c)) && fields.All(f=>head[0].Contains(f,StringComparison.OrdinalIgnoreCase)))
            throw new InvalidDataException("The first row looks like an example. Put a row with the field names above it.");
        if (rows.Length==1) throw new InvalidDataException("Add at least one text under the first row.");
        if (rows.Length-1>MaxTexts) throw new InvalidDataException($"Use up to {MaxTexts} texts. This has {rows.Length-1}.");
        var examples = new List<FieldExample>();
        int skipped = 0;
        foreach (var (number,cells) in rows.Skip(1))
        {
            if (cells.Skip(width).Any(c=>c.Length>0)) throw new InvalidDataException($"Row {number} has more columns than the first row.");
            if (cells[0].Length==0) throw new InvalidDataException($"Row {number} has no text in the first column.");
            var expected = fields.Select((_,i)=>i+1<cells.Count && cells[i+1].Length>0 ? Nothing.Contains(cells[i+1]) ? "" : cells[i+1] : null).ToArray();
            // A text with nothing to check would only take time.
            if (expected.All(v=>v==null)) { skipped++; continue; }
            if (FieldCheck.Ask(fields,cells[0]).Length>maxCharacters) throw new InvalidDataException($"The text in row {number} is too long. Use up to about {maxCharacters-500:N0} characters.");
            examples.Add(new(number,cells[0],expected));
        }
        if (examples.Count==0) throw new InvalidDataException("Add at least one value you expect, or - where a text does not say.");
        return new(fields,[.. examples],skipped);
    }

    static List<List<string>> Cells(string pasted)
    {
        var text = pasted.ReplaceLineEndings("\n");
        var rows = new List<List<string>> { new() };
        for (int i=0; ; i++)
        {
            if (!Quoted(text,i,rows.Count,out var cell,out int end))
            {
                end = text.IndexOfAny(['\t','\n'],i);
                if (end<0) end = text.Length;
                cell = text[i..end];
            }
            rows[^1].Add(cell.Trim());
            i = end;
            if (i>=text.Length) return rows;
            if (text[i]=='\n') rows.Add(new());
        }
    }

    // Spreadsheets put quotes around a cell with a line break, and double the quotes in it. With a tab inside, it could
    // also be two cells, and a guess could move the expected values to another field.
    static bool Quoted(string text,int start,int row,out string cell,out int end)
    {
        (cell,end) = ("",start);
        if (start>=text.Length || text[start]!='"') return false;
        var inside = new StringBuilder();
        for (int i=start+1; i<text.Length; i++)
        {
            if (text[i]!='"') inside.Append(text[i]);
            else if (i+1<text.Length && text[i+1]=='"') { inside.Append('"'); i++; }
            else
            {
                (cell,end) = (inside.ToString(),i+1);
                if (end<text.Length && text[end] is not ('\t' or '\n')) return false;
                return !cell.Contains('\t') ? true : throw new InvalidDataException($"Row {row} has a cell that starts with a quotation mark, and it is not clear where it ends. Take out that mark, or any tab in the cell.");
            }
        }
        return false;
    }
}

// What a model gave for one text, or why it gave nothing that can be used.
public sealed record TestedText(FieldExample Example,IReadOnlyList<FieldValue> Values,string? Problem)
{
    public IEnumerable<(string Expected,FieldValue Got)> Different => Problem!=null ? [] :
        Values.Select((got,i)=>(Example.Expected[i]!,got)).Where(v=>v.Item1!=null && !FieldTable.Same(v.Item1,v.got.Value));

    // Values to find, or fields to leave empty. Without a usable answer, none of them matched.
    (int Matched,int All) Count(bool empty)
    {
        int all = Example.Expected.Count(v=>v!=null && v.Length==0==empty);
        return (Problem!=null ? 0 : all-Different.Count(d=>d.Expected.Length==0==empty),all);
    }

    static (int Matched,int All) Sum(IEnumerable<TestedText> texts,bool empty) =>
        texts.Select(t=>t.Count(empty)).Aggregate((Matched: 0,All: 0),(sum,c)=>(sum.Matched+c.Matched,sum.All+c.All));

    public static string Score(IReadOnlyCollection<TestedText> texts)
    {
        var (found,empty) = (Sum(texts,false),Sum(texts,true));
        int failed = texts.Count(t=>t.Problem!=null);
        return $"{found.Matched+empty.Matched} of {found.All+empty.All} values matched"+(failed==0 ? "" : failed==1 ? ", 1 text failed" : $", {failed} texts failed");
    }

    // A model that fills in nothing gets every empty field right, so the two are also counted apart.
    public static string Details(IReadOnlyCollection<TestedText> texts)
    {
        var (found,empty) = (Sum(texts,false),Sum(texts,true));
        int failed = texts.Count(t=>t.Problem!=null);
        return string.Join('\n',new[]{
            found.All==0 ? "" : $"Values found: {found.Matched} of {found.All}",
            empty.All==0 ? "" : $"Correctly left empty: {empty.Matched} of {empty.All}",
            failed==0 ? "" : failed==1 ? "1 text got no usable answer, so none of its values matched." : $"{failed} texts got no usable answer, so none of their values matched."
        }.Where(line=>line.Length>0));
    }
}
