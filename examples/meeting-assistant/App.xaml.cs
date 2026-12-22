using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using System;
using System.IO;
using System.Linq;

namespace Desk;

public partial class App : Application
{
    MeetingWindow? window;
    public App() => InitializeComponent();
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new();
        window.Activate();
    }
}

public sealed partial class MeetingWindow : Window
{
    readonly string cache = Path.GetFullPath("../../../.local", AppContext.BaseDirectory);
    readonly TextBlock[] bodies;
    int offset;

    public MeetingWindow()
    {
        InitializeComponent();
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1030, 780));
        Panes.SizeChanged += (_, e) => {
            bool narrow = e.NewSize.Width < 740;
            Grid.SetColumnSpan(Source, narrow ? 2 : 1);
            Grid.SetColumnSpan(Draft, narrow ? 2 : 1);
            Grid.SetColumn(Draft, narrow ? 0 : 1);
            Grid.SetRow(Draft, narrow ? 1 : 0);
        };
        bodies = Minutes.Sections.Select(title => {
            var section = new StackPanel { Spacing = 4 };
            section.Children.Add(new TextBlock { Text = title, Style = (Style)Application.Current.Resources["BodyStrongTextBlockStyle"] });
            var body = new TextBlock { TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true };
            section.Children.Add(body);
            Results.Children.Add(section);
            return body;
        }).ToArray();
        Editor.TextChanged += (_, _) => Refresh();
        Query.TextChanged += (_, _) => offset = 0;
        Query.KeyDown += (_, e) => { if (e.Key == Windows.System.VirtualKey.Enter) Search(); };
        Open.Click += (_, _) => Import();
        Save.Click += (_, _) => Export();
        Find.Click += (_, _) => Search();
        Import();
        if (Environment.GetCommandLineArgs().Contains("--smoke"))
        {
            Environment.ExitCode = 1;
            Open.Loaded += Smoke;
        }
    }

    void Refresh()
    {
        offset = 0;
        try
        {
            var notes = Minutes.Extract(Editor.Text);
            for (int i = 0; i < bodies.Length; i++) bodies[i].Text = notes[i];
            Save.IsEnabled = true;
            Status.Text = "Export to .local to keep your changes.";
        }
        catch (InvalidDataException ex)
        {
            Save.IsEnabled = false;
            foreach (var body in bodies) body.Text = "";
            Status.Text = ex.Message;
        }
    }

    void Import()
    {
        try
        {
            Editor.Text = Minutes.Import(Filename.Text == "sample.txt" ? AppContext.BaseDirectory : Cache(), Filename.Text);
            Refresh();
        }
        catch (InvalidDataException ex) { Status.Text = "Not imported. " + ex.Message; }
        catch (Exception) { Status.Text = "Not imported. Check the filename and UTF-8 encoding in .local."; }
    }

    string Cache()
    {
        if (File.GetAttributes(cache).HasFlag(FileAttributes.ReparsePoint)) throw new IOException();
        return cache;
    }

    string? Export()
    {
        try
        {
            var name = Minutes.Export(Cache(), Editor.Text);
            Status.Text = "Saved .local/" + name;
            return name;
        }
        catch (Exception) { Status.Text = "Not saved. Check the transcript and write access to .local."; return null; }
    }

    void Search()
    {
        string term = Query.Text.Trim();
        if (term.Length == 0) { Status.Text = "Enter text to find."; return; }
        int at = Editor.Text.IndexOf(term, Math.Min(offset, Editor.Text.Length), StringComparison.OrdinalIgnoreCase);
        if (at < 0) at = Editor.Text.IndexOf(term, StringComparison.OrdinalIgnoreCase);
        if (at < 0) { Status.Text = "No match. Try another phrase."; return; }
        Editor.Focus(FocusState.Programmatic);
        Editor.Select(at, term.Length);
        offset = at + term.Length;
        Status.Text = "Match selected in the transcript.";
    }
}
