using System.Collections.Generic;
using System.Linq;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

// What to do with a text: shorten it, follow the person's own instruction, or find these fields.
sealed record Job(string? Instruction=null,string? Fields=null,bool Test=false)
{
    public string[] Names => (Fields ?? "").Split(new[]{',',';','\n'},System.StringSplitOptions.RemoveEmptyEntries|System.StringSplitOptions.TrimEntries);
    public string Result => Test ? "test" : Fields!=null ? "fields" : Instruction!=null ? "answer" : "summary";
    public string Expected => Test ? "The number of matches appears here, with each value that differs from yours."
        : Fields!=null ? "The fields appear here, each with the sentence it came from."
        : Instruction!=null ? "The answer appears here." : "The summary appears here, with the sentences to check.";
}

// One result with what to check, or a note about why there is none.
public sealed partial class SummaryCard : UserControl
{
    string by = "", details = "", score = "";
    bool whole;
    (string Text,Job Job) about = ("",new());

    // The model this summary or note came from.
    internal InstalledModel? Model { get; set; }

    // What the model was asked to do.
    internal Job Job => about.Job;

    // The name LM Studio used for this answer.
    internal string? ServerName { get; set; }

    // The port it came from, if Ollama or LM Studio gave it.
    internal int Port { get; set; }

    // Whether this is the finished result for exactly this.
    internal bool Has(string text,Job job,string? id) => whole && ResultActions.Visibility==Visibility.Visible && (text,job)==about && Model?.Id==id;

    public SummaryCard()
    {
        InitializeComponent();
        Empty();
    }

    internal void Empty() { Model = null; Say("\uE8A1",new Job().Expected); }

    internal void Say(string glyph,string text)
    {
        ResultDone.Visibility = ResultActions.Visibility = Visibility.Collapsed;
        ResultEmpty.Visibility = Visibility.Visible;
        // Hidden text would still be there after clearing.
        ResultText.Text = ResultFacts.Text = "";
        about = ("",new());
        Checks.Children.Clear();
        ResultIcon.Glyph = glyph;
        ResultNote.Text = text;
    }

    internal void Draft(string text)
    {
        ResultEmpty.Visibility = Checks.Visibility = ResultActions.Visibility = ResultFacts.Visibility = Visibility.Collapsed;
        ResultDone.Visibility = Visibility.Visible;
        ResultText.Visibility = Visibility.Visible;
        ResultTitle.Text = "Draft, not finished";
        ResultText.Text = text;
    }

    internal void Finish(string text,Job job,string result,IReadOnlyList<FieldValue> fields,string name,string facts)
    {
        Draft(result);
        (about,by,details,whole) = ((text,job),name,facts,true);
        if (job.Fields!=null) ShowFields(fields);
        else if (job.Instruction==null) ShowChecks(text,result);
        else
        {
            Checks.Children.Clear();
            Checks.Children.Add(new TextBlock { Text="Explorer can only check summaries and fields. Compare this answer with your text yourself.", Style=Shell.Look("Small") });
        }
        ResultFacts.Visibility = Checks.Visibility = ResultActions.Visibility = Visibility.Visible;
    }

    // Counts only the texts that were finished. Stopped says why there are fewer.
    internal void FinishTest(string text,Job job,IReadOnlyList<TestedText> texts,string name,string facts,string? stopped)
    {
        Draft("");
        (about,by,details,score,whole) = ((text,job),name,facts,TestedText.Score(texts),stopped==null);
        ResultText.Visibility = Visibility.Collapsed;
        Checks.Children.Clear();
        void Put(Panel to,string look,string line) => to.Children.Add(new TextBlock { Text=line, Style=Shell.Look(look), IsTextSelectionEnabled=true });
        void Add(string look,string line) => Put(Checks,look,line);
        void Divide() => Checks.Children.Add(new Border { Style=Shell.Look("Divider"), Margin=new(0,4,0,4) });
        if (stopped!=null) Add("Text",stopped);
        Add("Text",TestedText.Details(texts));
        foreach (var tested in texts.Where(t=>t.Problem!=null || t.Different.Any()))
        {
            var start = string.Join(' ',tested.Example.Text.Split((char[]?)null,System.StringSplitOptions.RemoveEmptyEntries));
            Divide();
            Add("Note",$"Row {tested.Example.Row}: {(start.Length>70 ? start[..(start.LastIndexOf(' ',70) is > 40 and var word ? word : 70)]+"\u2026" : start)}");
            if (tested.Problem!=null) Add("Text",$"No usable answer. {tested.Problem}");
            foreach (var (expected,got) in tested.Different)
            {
                var value = new StackPanel { Spacing=2 };
                Checks.Children.Add(value);
                Put(value,"Strong",got.Name);
                Put(value,"Text",$"You expected: {(expected.Length>0 ? expected : "(empty)")}\nThe model gave: {got.Value ?? "(empty)"}{(got.Value!=null && got.Source==null ? " (not in the text)" : "")}");
            }
        }
        Divide();
        int blank = texts.Sum(t=>t.Example.Expected.Count(v=>v==null));
        if (blank>0) Add("Small",blank==1 ? "1 blank cell was not checked." : $"{blank} blank cells were not checked.");
        Add("Small","This only compares words, so \u201C14 May\u201D and \u201CMay 14\u201D count as different. Decide for yourself which differences matter. A few texts cannot show that a model is always right.");
        ResultFacts.Visibility = Checks.Visibility = ResultActions.Visibility = Visibility.Visible;
    }

    // The model is named on top, and has its own way into an app, only when there are two.
    internal void Fit(string text,Job job,string name,string? id,bool comparing)
    {
        Who.Text = name;
        Who.Visibility = UseResult.Visibility = comparing ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(UseResult,$"Use in my app: {name}");
        // Beside a long result, the middle is out of sight.
        ResultEmpty.VerticalAlignment = comparing ? VerticalAlignment.Top : VerticalAlignment.Center;
        if (Model==null) ResultNote.Text = job.Expected;
        if (ResultActions.Visibility!=Visibility.Visible) return;
        var what = about.Job.Result;
        CopyResult.Visibility = about.Job.Test ? Visibility.Collapsed : Visibility.Visible;
        CopyResult.Content = about.Job.Fields!=null ? "Copy as JSON" : $"Copy {what}";
        AutomationProperties.SetName(CopyResult,comparing ? $"{CopyResult.Content} from {name}" : (string)CopyResult.Content);
        bool current = (text,job)==about && Model?.Id==id;
        ResultTitle.Text = about.Job.Test ? current ? score : $"Earlier test: {score}" : current ? char.ToUpperInvariant(what[0])+what[1..] : $"Earlier {what}";
        ResultFacts.Text = comparing ? details : $"{by}  \u00B7  {details}";
    }

    // The JSON stays in ResultText for copying. People read the rows.
    void ShowFields(IReadOnlyList<FieldValue> fields)
    {
        ResultText.Visibility = Visibility.Collapsed;
        Checks.Children.Clear();
        foreach (var field in fields)
        {
            var row = new StackPanel { Spacing=2 };
            row.Children.Add(new TextBlock { Text=field.Name, Style=Shell.Look("Note") });
            row.Children.Add(new TextBlock { Text=field.Value ?? "Left empty", Style=Shell.Look(field.Value==null ? "Note" : "Strong"), IsTextSelectionEnabled=true });
            if (field.Source!=null) row.Children.Add(Shell.Mark(new TextBlock { Style=Shell.Look("Text"), IsTextSelectionEnabled=true },field.Source,new[]{ (field.Start,field.Length) }));
            else if (field.Value!=null)
            {
                var warning = new StackPanel { Orientation=Orientation.Horizontal, Spacing=8 };
                var icon = Shell.Icon("\uE7BA","CautionIcon");
                icon.FontSize = 16;
                warning.Children.Add(icon);
                warning.Children.Add(new TextBlock { Text="Not in your text in these words", Style=Shell.Look("Text") });
                row.Children.Add(warning);
            }
            Checks.Children.Add(row);
            Checks.Children.Add(new Border { Style=Shell.Look("Divider"), Margin=new(0,4,0,4) });
        }
        Checks.Children.Add(new TextBlock { Text="A value from your text can still be in the wrong field, and an empty one can be a miss. Check each sentence.", Style=Shell.Look("Small") });
    }

    // The part of this page that other apps leave to the reader.
    void ShowChecks(string text,string summary)
    {
        Checks.Children.Clear();
        var check = SummaryCheck.Compare(text,summary);
        void Group(string glyph,string look,string title,IReadOnlyList<string> sentences)
        {
            var body = new StackPanel { Spacing=6 };
            body.Children.Add(new TextBlock { Text=title, Style=Shell.Look("Strong") });
            foreach (var sentence in sentences) body.Children.Add(Shell.Mark(new TextBlock { Style=Shell.Look("Text"), IsTextSelectionEnabled=true },sentence));
            var row = new Grid { ColumnSpacing=12 };
            row.ColumnDefinitions.Add(new() { Width=GridLength.Auto });
            row.ColumnDefinitions.Add(new() { Width=new(1,GridUnitType.Star) });
            var icon = Shell.Icon(glyph,look);
            (icon.FontSize,icon.VerticalAlignment,icon.Margin) = (16,VerticalAlignment.Top,new(0,2,0,0));
            row.Children.Add(icon);
            Grid.SetColumn(body,1);
            row.Children.Add(body);
            Checks.Children.Add(new Border { Style=Shell.Look("Divider"), Margin=new(0,4,0,4) });
            Checks.Children.Add(row);
        }
        if (summary.Length>=text.Length*0.95) Group("\uE7BA","CautionIcon","Not shorter than your text. The model may have copied it, so try another one.",[]);
        if (check.Changed.Count>0) Group("\uE7BA","CautionIcon","May be changed or missing in the summary",check.Changed);
        if (check.New.Count>0) Group("\uE7BA","CautionIcon","Has a number or date your text does not",check.New);
        if (check.Others.Count>0) Group("\uE7B3","QuietIcon","Compare these with the summary too",check.Others);
        if (Checks.Children.Count==0) Group("\uE73E","AccentIcon","No sentences with words like \u201Cnot\u201D or \u201Cif\u201D, and no new numbers or dates",[]);
        Checks.Children.Add(new TextBlock { Text="This only compares words, in English. It misses mistakes such as swapped names.", Style=Shell.Look("Small") });
    }
}