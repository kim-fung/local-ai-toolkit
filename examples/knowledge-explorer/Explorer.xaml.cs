using Microsoft.Win32;
using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

public partial class Explorer : Window
{
    Library Current => (Library)Bases.SelectedItem;
    bool syncing;
    bool searching;
    readonly CancellationTokenSource lifetime = new();
    Func<Passage[], string, CancellationToken, Task<Passage[]>> rank = Semantic.Rank;

    [STAThread]
    public static int Main(string[] args)
    {
        var app = new Application();
        var window = new Explorer();
        if (!args.Contains("--smoke")) return app.Run(window);
        app.ShutdownMode = ShutdownMode.OnMainWindowClose;
        File.Delete(CapturePath);
        File.Delete(AnswerCapturePath);
        bool completed = false;
        window.ContentRendered += async (_, _) =>
        {
            if (args.Contains("--close-early")) { window.Close(); return; }
            try
            {
                await window.Smoke(args.Contains("--semantic"), args.Contains("--qwen"));
                if (window.lifetime.IsCancellationRequested) return;
                completed = true;
                app.Shutdown(0);
            }
            catch (Exception e) { Console.Error.WriteLine(e); app.Shutdown(1); }
        };
        var exit = app.Run(window);
        if (completed) return exit;
        Console.Error.WriteLine("FAIL smoke window closed before checks completed.");
        return 1;
    }

    public Explorer()
    {
        InitializeComponent();
        CreateBase(this, new RoutedEventArgs());
    }

    protected override void OnClosed(EventArgs e)
    {
        lifetime.Cancel();
        lifetime.Dispose();
        base.OnClosed(e);
    }

    void CreateBase(object sender, RoutedEventArgs e)
    {
        var library = new Library($"Library {Bases.Items.Count + 1}");
        Bases.Items.Add(library);
        Bases.SelectedItem = library;
        NewBase.IsEnabled = Bases.Items.Count < 8;
    }

    void SwitchBase(object sender, SelectionChangedEventArgs e)
    {
        Query.Clear();
        Refresh();
    }

    void Refresh(int index = 0)
    {
        Sources.ItemsSource = null;
        Sources.ItemsSource = Current.Sources;
        Count.Text = $"Sources ({Current.Sources.Count})";
        Sources.SelectedIndex = Math.Min(index, Current.Sources.Count - 1);
        ShowSource(Sources.SelectedItem as Source);
        ClearResults();
    }

    void ClearResults()
    {
        ClearAnswer();
        Results.ItemsSource = null;
        ResultsTitle.Text = "Passages";
        Hint.Text = Current.Sources.Count == 0 ? "Import a UTF-8 .txt or .md file to start. Each file can be up to 256 KiB."
            : "Search this knowledge base or choose a source to read it in full.";
        Status.Text = Current.Sources.Count == 0 ? "No sources in this knowledge base." : "Ready to search imported snapshots.";
        Preview.Select(0, 0);
        TitleLine.Text = (Sources.SelectedItem as Source)?.Name ?? "Source preview";
    }

    void InvalidateResults(object sender, RoutedEventArgs e)
    {
        if (Bases.SelectedItem != null) ClearResults();
    }

    void Pick(object sender, RoutedEventArgs e)
    {
        var dialog = new OpenFileDialog { Multiselect = true, Filter = "Text and Markdown|*.txt;*.md", AddToRecent = false };
        if (dialog.ShowDialog(this) == true) ImportFiles(dialog.FileNames);
    }

    void ImportFiles(params string[] files)
    {
        int failed = 0;
        string reason = "";
        foreach (var file in files)
        {
            try { Current.Import(file); }
            catch (InvalidOperationException ex) { failed++; reason = ex.Message; }
            catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException or ArgumentException or NotSupportedException)
            { failed++; reason = "Choose readable, nonempty local UTF-8 .txt or .md files up to 256 KiB, without links."; }
        }
        Refresh(Current.Sources.Count - 1);
        Status.Text = $"Imported: {files.Length - failed}. Skipped: {failed}. {reason}";
    }

    void Revoke(object sender, RoutedEventArgs e)
    {
        if (Sources.SelectedItem is not Source source) return;
        Current.Sources.Remove(source);
        Refresh();
        Status.Text = "Removed from this knowledge base. The original file is unchanged.";
    }

    void ShowSource(Source? source)
    {
        Remove.IsEnabled = source != null;
        TitleLine.Text = source?.Name ?? "Source preview";
        Location.ToolTip = Location.Text = source?.Path ?? "";
        Preview.Text = source?.Text ?? "";
        Preview.ScrollToHome();
    }

    void Browse(object sender, SelectionChangedEventArgs e)
    {
        if (syncing) return;
        Results.SelectedIndex = -1;
        ShowSource(Sources.SelectedItem as Source);
    }

    void Inspect(object sender, SelectionChangedEventArgs e)
    {
        ClearAnswer();
        if (Results.SelectedItem is not Passage p)
        {
            TitleLine.Text = (Sources.SelectedItem as Source)?.Name ?? "Source preview";
            Preview.Select(0, 0);
            Status.Text = "Select a passage to ask local Qwen.";
            return;
        }
        Ask.IsEnabled = true;
        Status.Text = "Selected passage ready. Ask local Qwen with a question like ‘Where is the garden workshop?’";
        syncing = true;
        Sources.SelectedItem = p.Source;
        Sources.ScrollIntoView(p.Source);
        syncing = false;
        ShowSource(p.Source);
        TitleLine.Text = p.Citation;
        Preview.Select(p.Offset, p.Text.Length);
        Preview.UpdateLayout();
        int line = Preview.GetLineIndexFromCharacterIndex(p.Offset);
        if (line >= 0) Preview.ScrollToLine(line);
    }

    void Reset(object sender, RoutedEventArgs e)
    {
        Query.Clear();
        ClearResults();
        Query.Focus();
    }

    async void QueryKey(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter) { e.Handled = true; await Search(); }
    }

    async void SearchClick(object sender, RoutedEventArgs e) => await Search();

    async Task Search()
    {
        if (searching || lifetime.IsCancellationRequested) return;
        ClearResults();
        string query = Query.Text.Trim();
        if (Current.Sources.Count == 0) return;
        if (query.Length == 0) { Status.Text = "Enter a word or phrase to search."; Query.Focus(); return; }
        var passages = Current.Sources.SelectMany(s => s.Passages()).Take(20001).ToArray();
        if (passages.Length > 20000) { Status.Text = "Over 20,000 passages. Split sources across knowledge bases."; return; }
        Passage[] hits;
        string mode = "Keyword matches";
        if (Model.IsChecked == true)
        {
            searching = true;
            var content = (UIElement)Content;
            content.IsEnabled = false;
            Status.Text = "Checking local assets and comparing passages with MiniLM…";
            try { hits = await rank(passages, query, lifetime.Token); mode = "MiniLM suggestions (up to 10)"; }
            catch (Exception)
            {
                if (lifetime.IsCancellationRequested) return;
                hits = Passage.Keywords(passages, query);
                mode = "Keyword fallback (MiniLM unavailable, unsupported text or over 128 passages)";
            }
            finally
            {
                if (!lifetime.IsCancellationRequested) content.IsEnabled = true;
                searching = false;
            }
            if (lifetime.IsCancellationRequested) return;
        }
        else hits = Passage.Keywords(passages, query);
        ResultsTitle.Text = $"Passages ({hits.Length})";
        Hint.Text = hits.Length == 0 ? "No matches. Try fewer words or another knowledge base." : "";
        Results.ItemsSource = hits;
        if (hits.Length > 0) { Results.SelectedIndex = 0; Results.ScrollIntoView(hits[0]); }
        Status.Text = $"{mode}. Check the highlighted source before relying on a result.";
    }
}
