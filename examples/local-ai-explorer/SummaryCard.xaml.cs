using System.Collections.Generic;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

// One summary with the sentences to check, or a note about why there is none.
public sealed partial class SummaryCard : UserControl
{
    string by = "", details = "";
    (string Text,string? Instruction) about;

    // The model this summary or note came from.
    internal InstalledModel? Model { get; set; }

    // The person's own instruction that it followed, or null for a summary.
    internal string? Instruction => about.Instruction;

    // The name LM Studio used for this answer.
    internal string? ServerName { get; set; }

    public SummaryCard()
    {
        InitializeComponent();
        Empty();
    }

    internal void Empty() { Model = null; Say("\uE8A1","The summary appears here, with the sentences to check."); }

    internal void Say(string glyph,string text)
    {
        ResultDone.Visibility = ResultActions.Visibility = Visibility.Collapsed;
        ResultEmpty.Visibility = Visibility.Visible;
        // Hidden text would still be there after clearing.
        ResultText.Text = ResultFacts.Text = "";
        about = default;
        Checks.Children.Clear();
        ResultIcon.Glyph = glyph;
        ResultNote.Text = text;
    }

    internal void Draft(string text)
    {
        ResultEmpty.Visibility = Checks.Visibility = ResultActions.Visibility = ResultFacts.Visibility = Visibility.Collapsed;
        ResultDone.Visibility = Visibility.Visible;
        ResultTitle.Text = "Draft, not finished";
        ResultText.Text = text;
    }

    internal void Finish(string text,string? instruction,string summary,string name,string facts)
    {
        Draft(summary);
        (about,by,details) = ((text,instruction),name,facts);
        if (instruction==null) ShowChecks(text,summary);
        else
        {
            Checks.Children.Clear();
            Checks.Children.Add(new TextBlock { Text="Explorer can only check summaries. Compare this answer with your text yourself.", Style=Shell.Look("Small") });
        }
        ResultFacts.Visibility = Checks.Visibility = ResultActions.Visibility = Visibility.Visible;
    }

    // The model is named on top, and has its own way into an app, only when there are two.
    internal void Fit(string text,string? instruction,string name,bool comparing)
    {
        Who.Text = name;
        Who.Visibility = UseResult.Visibility = comparing ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(UseResult,$"Use in my app: {name}");
        AutomationProperties.SetName(CopyResult,comparing ? $"Copy from {name}" : "Copy");
        if (Model==null) ResultNote.Text = instruction==null ? "The summary appears here, with the sentences to check." : "The answer appears here.";
        if (ResultActions.Visibility!=Visibility.Visible) return;
        var what = about.Instruction==null ? "summary" : "answer";
        CopyResult.Content = $"Copy {what}";
        ResultTitle.Text = (text,instruction)==about ? char.ToUpperInvariant(what[0])+what[1..] : $"Earlier {what}";
        ResultFacts.Text = comparing ? details : $"{by}  \u00B7  {details}";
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