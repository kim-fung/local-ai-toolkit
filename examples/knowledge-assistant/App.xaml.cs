using System;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

public partial class App : Application
{
    DeskWindow? window;
    public App() => InitializeComponent();
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new DeskWindow();
        window.Activate();
    }
}

public sealed partial class DeskWindow : Window
{
    readonly Vault vault;
    readonly Mutex owner;
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(3) };
    Shelf[] shelves = [];
    new Shelf Current => shelves[Libraries.SelectedIndex];
    string searched = "";
    readonly bool synthetic;
    string Display(Source file) => synthetic ? "Synthetic files\\" + file.Name : file.Path;
    Hit[] hits = [];
    CancellationTokenSource? request;
    bool updating, busy, closed;

    public DeskWindow()
    {
        InitializeComponent();
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1060, 825));
        Layout.SizeChanged += (_, e) => {
            bool narrow = e.NewSize.Width < 770;
            Rail.Width = narrow ? new GridLength(1, GridUnitType.Star) : new GridLength(310);
            Grid.SetColumn(Reading, narrow ? 0 : 1);
            Grid.SetRow(Reading, narrow ? 1 : 0);
            Grid.SetColumnSpan(Reading, narrow ? 2 : 1);
            Grid.SetColumnSpan(Manage, narrow ? 2 : 1);
        };
        var args = Environment.GetCommandLineArgs();
        bool smoke = args.Contains("--smoke");
        var testId = smoke ? args[2] : Environment.GetEnvironmentVariable("WLAI_ASSISTANT_TEST_ID");
        synthetic = testId != null;
        string id = testId == null ? "user" : Guid.ParseExact(testId, "N").ToString("N");
        string root = synthetic ? Path.Combine(AppContext.BaseDirectory, id) :
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "WindowsLocalAI", "KnowledgeAssistant");
        vault = new(root);
        // Existence is the lease; a rejected window must not extend its lifetime.
        owner = new Mutex(false, "Local\\WindowsLocalAI.KnowledgeAssistant." + id, out bool first);
        Manage.IsEnabled = History.IsEnabled = Clear.IsEnabled = false;
        if (!first) { owner.Dispose(); Status.Text = "Close the other assistant window first. Then launch again."; return; }
        Closed += (_, _) => { closed = true; request?.Cancel(); timer.Stop(); owner.Dispose(); };
        if (smoke) Environment.ExitCode = 1;
        Layout.Loaded += async (_, _) => {
            try { shelves = await vault.Load(); }
            catch { Status.Text = "Cannot open saved libraries. Check your Windows account and storage permissions."; return; }
            Show(0);
            Enable();
            if (smoke) await Smoke(root, args.Contains("--local"));
        };
        Create.Click += async (_, _) => await Edit(Add);
        Import.Click += async (_, _) => await Edit(ImportFile);
        Remove.Click += async (_, _) => await Edit(() => Replace(Current.Remove(Sources.SelectedIndex), "File removed. Original unchanged."));
        Delete.Click += async (_, _) => { DeleteMenu.Flyout.Hide(); await Edit(DeleteShelf); };
        Clear.Click += async (_, _) => await Edit(() => Replace(Current with { History = [] }, "History cleared."));
        Libraries.SelectionChanged += (_, _) => { if (!updating && Libraries.SelectedIndex >= 0) { Refresh(); Enable(); } };
        Sources.SelectionChanged += (_, _) => Location.Text = Sources.SelectedIndex < 0 ? "" : Display(Current.Files[Sources.SelectedIndex].File);
        Question.TextChanged += (_, _) => { if (!busy && hits.Length > 0 && Question.Text.Trim() != searched) Reset("Question changed. Search again."); };
        Hybrid.Click += (_, _) => Reset("Search again to apply this setting.");
        Generate.Click += (_, _) => Reset("Search again to apply this setting.");
        Results.SelectionChanged += (_, _) => Inspect();
        History.SelectionChanged += (_, _) => {
            if (History.SelectedItem is string q) { Question.Text = q; History.SelectedIndex = -1; }
        };
        Ask.Click += async (_, _) => await Search();
        Question.KeyDown += async (_, e) => {
            if (e.Key == Windows.System.VirtualKey.Enter && Ask.IsEnabled) { e.Handled = true; await Search(); }
        };
        Cancel.Click += (_, _) => request?.Cancel();
        timer.Tick += (_, _) => Verify();
    }

    void Enable()
    {
        Manage.IsEnabled = !busy;
        History.IsEnabled = Clear.IsEnabled = !busy && History.Items.Count > 0;
        Inputs.IsEnabled = Ask.IsEnabled = !busy && Sources.Items.Count > 0;
        Cancel.IsEnabled = request != null;
    }

    void Reset(string status)
    {
        timer.Stop();
        hits = [];
        Results.Items.Clear();
        Answer.Text = Citation.Text = Preview.Text = "";
        Evidence.Visibility = Answer.Visibility = Visibility.Collapsed;
        Status.Text = status;
    }

    void Show(int selected)
    {
        updating = true;
        Libraries.Items.Clear();
        foreach (var shelf in shelves) Libraries.Items.Add(shelf.Name);
        Libraries.SelectedIndex = Math.Min(selected, shelves.Length - 1);
        updating = false;
        Refresh();
    }

    void Refresh()
    {
        Reset(shelves.Length == 0 ? "Create a library to start. No files are scanned automatically." : "Import a file or search this library.");
        Question.Text = PathInput.Text = NameInput.Text = Location.Text = "";
        History.Items.Clear();
        Sources.Items.Clear();
        FilesPanel.Visibility = shelves.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
        if (shelves.Length == 0) return;
        foreach (var doc in Current.Files) Sources.Items.Add(doc.File.Name + (doc.Current() ? "" : " · update needed"));
        Remove.IsEnabled = Sources.Items.Count > 0;
        if (Remove.IsEnabled) Sources.SelectedIndex = Sources.Items.Count - 1;
        foreach (var q in Current.History) History.Items.Add(q);
    }

    async Task Edit(Func<Task> action)
    {
        if (busy) return;
        busy = true;
        Enable();
        Reset("Saving locally…");
        try { await action(); }
        catch (Notice n) { Status.Text = n.Message; }
        catch { Status.Text = "Not saved. Check the local file path, UTF-8 encoding, size and permissions."; }
        finally { busy = false; Enable(); }
    }

    async Task Save(Shelf[] next, int selected, string message)
    {
        await vault.Save(next);
        shelves = next;
        Show(selected);
        Status.Text = message;
    }

    Task Add()
    {
        var name = NameInput.Text.Trim();
        if (name.Length == 0 || shelves.Any(s => name.Equals(s.Name, StringComparison.OrdinalIgnoreCase)))
            throw new Notice("Enter a unique library name.");
        if (shelves.Length >= 8) throw new Notice("Delete a library first. You can keep eight.");
        return Save([..shelves, new(name, [], [])], shelves.Length, "Library created. Enter a file path to import.");
    }

    Task ImportFile() => Replace(Current.Import(PathInput.Text.Trim().Trim('"')), "Indexed locally. Search this library.");
    Task DeleteShelf() => Save(shelves.Where(s => s != Current).ToArray(), 0, "Library deleted. Originals unchanged.");
    Shelf[] Changed(Shelf next) => shelves.Select(s => s == Current ? next : s).ToArray();
    Task Replace(Shelf next, string message) => Save(Changed(next), Libraries.SelectedIndex, message);

    async Task Search()
    {
        if (busy) return;
        var q = Question.Text.Trim();
        var shelf = Current;
        bool hybrid = Hybrid.IsChecked == true, generate = Generate.IsChecked == true;
        using var op = request = new CancellationTokenSource();
        busy = true;
        Enable();
        Reset(hybrid ? "Indexing new passages and searching with MiniLM…" : "Checking source files…");
        try
        {
            var (indexed, ranked) = await Task.Run(() => shelf.Search(q, hybrid, op.Token));
            op.Token.ThrowIfCancellationRequested();
            indexed.RequireCurrent();
            var supported = ranked.Where(h => h.Supports(q)).ToArray();
            string? quote = supported.Length == 1 ? supported[0].Row.Text : null;
            string status = quote == null ? "No single supported answer. Try a more specific question." : "Exact source quote";
            if (quote != null && generate)
            {
                Status.Text = "Checking Qwen’s answer against the source…";
                var json = await Semantic.Run("../knowledge-explorer/answer.ps1", JsonSerializer.Serialize(new[] { q, quote }), TimeSpan.FromSeconds(120), op.Token);
                if (JsonSerializer.Deserialize<string>(json) != quote) { quote = null; status = "No answer. Qwen did not match the source."; }
                else status = "Qwen · exact source quote";
            }
            op.Token.ThrowIfCancellationRequested();
            indexed.RequireCurrent();
            Cancel.IsEnabled = false;
            var next = Changed(indexed.Remember(q));
            await vault.Save(next);
            shelves = next;
            if (closed) return;
            History.Items.Clear();
            foreach (var item in Current.History) History.Items.Add(item);
            Current.RequireCurrent();
            searched = q;
            hits = ranked;
            Status.Text = status + (hybrid ? "  ·  Hybrid search" : "  ·  Keywords");
            if (hits.Length == 0) return;
            foreach (var h in hits) Results.Items.Add($"{h.Doc.File.Name} · line {h.Row.Line}   {h.Row.Text}");
            Evidence.Visibility = Visibility.Visible;
            Results.SelectedIndex = quote == null ? 0 : Array.IndexOf(hits, supported[0]);
            if (quote != null && hits.Length > 0) { Answer.Text = quote; Answer.Visibility = Visibility.Visible; }
            if (hits.Length > 0) timer.Start();
        }
        catch (Notice n) { Reset(n.Message); }
        catch (OperationCanceledException) { Reset(op.IsCancellationRequested ? "Cancelled. Ready to retry." : "Model timed out. Try keywords."); }
        catch { Reset("Search failed. Check local storage or turn off cached models and retry."); }
        finally { request = null; busy = false; if (!closed) Enable(); }
    }

    bool Verify()
    {
        if (hits.Length == 0) return false;
        if (Current.Files.All(d => d.Current())) return true;
        Reset("Evidence expired. Update or remove changed or missing files.");
        return false;
    }

    void Inspect()
    {
        if (Results.SelectedIndex < 0 || !Verify()) return;
        var hit = hits[Results.SelectedIndex];
        Sources.SelectedIndex = Array.IndexOf(Current.Files, hit.Doc);
        var row = hit.Row;
        if (Answer.Text.Length > 0 && Answer.Text != row.Text)
        {
            Answer.Text = ""; Answer.Visibility = Visibility.Collapsed;
            Status.Text = "Inspecting another match. Search again to restore the answer.";
        }
        var score = Hybrid.IsChecked == true ? row.Vector?.Length == 384 ? $" · MiniLM {hit.Meaning:F2}" : " · keywords only" : "";
        Citation.Text = $"{Display(hit.Doc.File)}\nLine {row.Line} · span [{row.Start}, {row.Start+row.Text.Length}) · words {hit.Words:P0}{score}";
        var text = hit.Doc.File.Text;
        int start = Math.Max(0, row.Start - 100), end = Math.Min(text.Length, row.Start + row.Text.Length + 100);
        if (char.IsLowSurrogate(text[start])) start--;
        if (end < text.Length && char.IsLowSurrogate(text[end])) end++;
        Preview.Text = text[start..end];
        Preview.Select(row.Start - start, row.Text.Length);
    }
}
