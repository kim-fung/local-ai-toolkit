using System;
using System.Collections.Generic;
using System.Linq;
using Lait.Integration;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Media;

namespace Desk;

// Home, and the small pieces every page builds its rows from.
public sealed partial class Shell
{
    void InitHome()
    {
        Mark(DemoText,"The walk goes ahead on Sunday unless it rains.");
        Mark(DemoSummary,"The walk goes ahead on Sunday if it rains.");
        HomeMain.Click += async (_,_) => {
            if (scan==null) await FindMyModels();
            else if (Runnable.Length>0) Go(TryItem);
            else if (!foundryInstalled) await FindMyModels();
            else Go(ModelsItem,1);
        };
        HomeSecond.Click += (_,_) => Go(ModelsItem);
        HomeLinks.Children.Add(new TextBlock { Text="More to try", Style=Look("Section") });
        HomeLinks.Children.Add(Link("\uE721","Search your text","Find words in a text, then compare with a model that finds similar meanings.",()=>Go(ExamplesItem)));
        HomeLinks.Children.Add(Link("\uE8B9","Look at pictures","See what two small models make of a drawing or your own picture.",()=>Go(ExamplesItem,1)));
        HomeLinks.Children.Add(Link("\uE977","Check this PC","Find out what size of model fits in its memory.",()=>Go(ThisPcItem)));
        ShowHome();
    }

    void ShowHome()
    {
        HomeModels.Children.Clear();
        int count = Saved;
        var runnable = Runnable;
        // The example makes the point once. After that, the models matter more.
        bool found = count>0;
        Demo.Visibility = GlowTeal.Visibility = found ? Visibility.Collapsed : Visibility.Visible;
        Hero.MinHeight = found ? 0 : 300;
        GlowBlue.Margin = found ? new(0,-440,-180,0) : new(0,-300,-180,0);
        HomeTitle.FontSize = found ? 28 : 32;
        HomeTitle.Text = scan==null ? "Try the AI models already on your PC" : count==0 ? "No models on this PC yet" : count==1 ? "1 model on this PC" : $"{count:N0} models on this PC";
        HomeText.Text = scan==null ? "Find them, run one on your own text, and see which sentences to check before you trust the answer."
            : count==0 ? "Explorer looked where Foundry Local, LM Studio, Ollama and Hugging Face save theirs. "+(foundryInstalled ? "You can get a small one to start with." : "Save a small one in Ollama or LM Studio, then look again.")
            : runnable.Length==0 ? "Explorer cannot run any of them itself. See what each one needs, or "+(foundryInstalled ? "get one that it can." : "save one in Ollama or LM Studio and look again.")
            : $"{(runnable.Length==count ? "Explorer can try all of them." : $"Explorer can try {runnable.Length:N0} of them.")} All {count:N0} use {Size(scan!.Bytes)} of disk space.";
        HomeMain.Content = scan==null ? "Find my models" : runnable.Length>0 ? "Try a model" : foundryInstalled ? "Get a model" : "Look again";
        HomeSecond.Content = "See all models";
        HomeSecond.Visibility = count>0 ? Visibility.Visible : Visibility.Collapsed;
        HomeModels.Visibility = runnable.Length>0 ? Visibility.Visible : Visibility.Collapsed;
        if (runnable.Length==0) return;
        HomeModels.Children.Add(new TextBlock { Text="Models to try", Style=Look("Section") });
        foreach (var model in runnable.Take(3)) HomeModels.Children.Add(ModelRow(model));
    }

    internal static Style Look(string name) => (Style)Application.Current.Resources[name];

    static Border Card(UIElement content,string name)
    {
        var card = new Border { Child=content, Style=Look("Card"), Padding=new(16,12,12,12) };
        AutomationProperties.SetName(card,name);
        return card;
    }

    static IEnumerable<T> Inside<T>(DependencyObject at) where T : DependencyObject
    {
        for (int i=0; i<VisualTreeHelper.GetChildrenCount(at); i++)
        {
            var child = VisualTreeHelper.GetChild(at,i);
            if (child is T match) yield return match;
            foreach (var deeper in Inside<T>(child)) yield return deeper;
        }
    }

    // An icon or badge, two lines of text and something at the end.
    static Grid Row(FrameworkElement lead,string title,string detail,FrameworkElement? end=null)
    {
        var row = new Grid { ColumnSpacing=14 };
        foreach (var width in new[]{GridLength.Auto,new GridLength(1,GridUnitType.Star),GridLength.Auto}) row.ColumnDefinitions.Add(new() { Width=width });
        lead.VerticalAlignment = VerticalAlignment.Center;
        row.Children.Add(lead);
        var text = new StackPanel { VerticalAlignment=VerticalAlignment.Center };
        text.Children.Add(new TextBlock { Text=title, Style=Look("Strong") });
        if (detail.Length>0) text.Children.Add(new TextBlock { Text=detail, Style=Look("Note") });
        Grid.SetColumn(text,1);
        row.Children.Add(text);
        if (end==null) return row;
        end.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(end,2);
        row.Children.Add(end);
        return row;
    }

    internal static FontIcon Icon(string glyph,string look="AccentIcon") => new() { Glyph=glyph, Style=Look(look) };

    static Button Link(string glyph,string title,string detail,Action open)
    {
        var button = new Button { Content=Row(Icon(glyph),title,detail,new FontIcon { Glyph="\uE76C", FontSize=12 }), HorizontalAlignment=HorizontalAlignment.Stretch,
            HorizontalContentAlignment=HorizontalAlignment.Stretch, CornerRadius=new(8), Padding=new(18,12,18,12) };
        AutomationProperties.SetName(button,$"{title}. {detail}");
        button.Click += (_,_) => open();
        return button;
    }

    // White text on each of these has a contrast of at least 5 to 1.
    static (string Letters,Windows.UI.Color Color) AppMark(string app) => app switch {
        ModelScan.Foundry => ("F",Windows.UI.Color.FromArgb(255,0,99,177)),
        ModelScan.LmStudio => ("LM",Windows.UI.Color.FromArgb(255,116,77,169)),
        ModelScan.Ollama => ("O",Windows.UI.Color.FromArgb(255,11,117,106)),
        ModelScan.HuggingFace => ("HF",Windows.UI.Color.FromArgb(255,150,84,0)),
        _ => ("?",Windows.UI.Color.FromArgb(255,96,94,92))
    };

    static Border Badge(string app)
    {
        var (letters,color) = AppMark(app);
        var badge = new Border { Width=36, Height=36, CornerRadius=new(8), Background=new SolidColorBrush(color), Child=new TextBlock { Text=letters, FontSize=13,
            FontWeight=FontWeights.SemiBold, Foreground=new SolidColorBrush(Microsoft.UI.Colors.White), HorizontalAlignment=HorizontalAlignment.Center, VerticalAlignment=VerticalAlignment.Center } };
        AutomationProperties.SetAccessibilityView(badge,Microsoft.UI.Xaml.Automation.Peers.AccessibilityView.Raw);
        return badge;
    }

    // Highlights words such as "unless" and "not", like a marker pen. Black on amber is easy to read in light and dark.
    // All highlights share these brushes, so they follow a change of contrast theme together.
    static readonly SolidColorBrush MarkFill = new(), MarkText = new();

    static void ColorMarks(bool highContrast)
    {
        var system = new Windows.UI.ViewManagement.UISettings();
        MarkFill.Color = highContrast ? system.UIElementColor(Windows.UI.ViewManagement.UIElementType.Highlight) : Windows.UI.Color.FromArgb(255,255,212,92);
        MarkText.Color = highContrast ? system.UIElementColor(Windows.UI.ViewManagement.UIElementType.HighlightText) : Microsoft.UI.Colors.Black;
    }

    internal static TextBlock Mark(TextBlock block,string sentence,string? find=null) => Mark(block,sentence,find==null ? SummaryCheck.RiskyWords(sentence)
        : find.Split((char[]?)null,StringSplitOptions.RemoveEmptyEntries).Select(w=>(Start: sentence.IndexOf(w,StringComparison.OrdinalIgnoreCase),w.Length)).Where(w=>w.Start>=0).ToArray());

    internal static TextBlock Mark(TextBlock block,string sentence,IReadOnlyList<(int Start,int Length)> words)
    {
        block.Text = sentence;
        block.TextHighlighters.Clear();
        if (words.Count==0) return block;
        var light = new TextHighlighter { Background=MarkFill, Foreground=MarkText };
        foreach (var (start,length) in words) light.Ranges.Add(new TextRange { StartIndex=start, Length=length });
        block.TextHighlighters.Add(light);
        return block;
    }

    static string Size(long bytes) => bytes>=1L<<30 ? $"{bytes/1073741824d:#,0.#} GB" : bytes<1<<20 ? "Under 1 MB" : $"{bytes/1048576d:N0} MB";
}
