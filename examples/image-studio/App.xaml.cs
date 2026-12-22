using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media.Imaging;

namespace Desk;

public partial class App : Application
{
    StudioWindow? window;
    public App() => InitializeComponent();
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new StudioWindow();
        window.Activate();
    }
}

sealed record Catalog(Photo[] Images);
sealed record Photo(string Id, string[] Paths, string[] MobileNet)
{
    public string? ProvisionalCaption { get; set; }
    public string Tags = "", Alt = "";
    public bool Approved, Dirty;
    public string Names => string.Join("  ·  ", Paths.Select(p => Path.GetFileName(p)));
    public bool Matches(string term) => string.Join('\n', Names, Tags, Alt, ProvisionalCaption,
        string.Join('\n', MobileNet)).Contains(term, StringComparison.OrdinalIgnoreCase);
    public override string ToString() => Path.GetFileName(Paths[0]) + (Paths.Length > 1 ? $"  ({Paths.Length})" : "");
}

public sealed partial class StudioWindow : Window
{
    readonly Guid session = Guid.NewGuid();
    string Library => Path.Combine(Path.GetTempPath(), "windows-local-ai", $"studio-{session}");
    Photo[] photos = [];
    Photo? current;
    bool busy, stopping, ownsLibrary, closing, markerFailed;
    CancellationTokenSource? deadline;

    public StudioWindow()
    {
        InitializeComponent();
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1100, 865));
        Viewport.SizeChanged += (_, e) => {
            bool stack = e.NewSize.Width < 780;
            Rail.Width = stack ? new GridLength(1, GridUnitType.Star) : new GridLength(280);
            Batch.ColumnDefinitions[1].Width = stack ? new GridLength(0) : new GridLength(1, GridUnitType.Star);
            Batch.ColumnSpacing = stack ? 0 : 24;
            Grid.SetRow(Editor, stack ? 1 : 0);
            Grid.SetColumn(Editor, stack ? 0 : 1);
        };
        Import.Click += async (_, _) => await LoadBatch();
        Caption.Click += async (_, _) => await Suggest();
        Export.Click += async (_, _) => await Save();
        Cancel.Click += (_, _) => Stop();
        Search.TextChanged += (_, _) => Filter();
        Copies.Click += (_, _) => Filter();
        Files.SelectionChanged += (_, _) => SelectPhoto();
        Tags.TextChanging += (_, _) => Edit();
        Alt.TextChanging += (_, _) => Edit();
        Reviewed.Click += (_, _) => Approve();
        AppWindow.Closing += (_, e) => e.Cancel = !MayClose();
        KeepEditing.Click += (_, _) => Prompt(false);
        Discard.Click += (_, _) => { if (DiscardChanges()) Close(); };
        SaveBeforeClose.Click += async (_, _) => { if (await ExportBeforeClose()) Close(); };
        if (Environment.GetCommandLineArgs().Contains("--smoke")) {
            Environment.ExitCode = 1;
            Import.Loaded += Smoke;
        }
    }

    bool MayClose()
    {
        if (closing) return true;
        if (busy) { Stop(); return false; }
        if (photos.Any(p => p.Dirty)) { Prompt(true); return false; }
        return PrepareClose();
    }

    void Prompt(bool show)
    {
        ClosePanel.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
        Footer.Visibility = show ? Visibility.Collapsed : Visibility.Visible;
        Viewport.IsEnabled = !show;
        if (!show) return;
        int drafts = photos.Count(p => p.Dirty && !p.Approved);
        SaveBeforeClose.IsEnabled = photos.Any(p => p.Approved);
        CloseMessage.Text = drafts == 0
            ? "Export reviewed images to the output folder and close, or discard all unsaved edits."
            : $"Unreviewed images with edits: {drafts}. Cancel to review them. Export saves reviewed images only and keeps drafts open. Discard loses all unsaved edits.";
        KeepEditing.Focus(FocusState.Programmatic);
    }

    bool PrepareClose()
    {
        if (!Clean()) { Status.Text = "Temporary files are in use. Close them and retry."; return false; }
        return closing = true;
    }

    bool DiscardChanges()
    {
        Prompt(false);
        return PrepareClose();
    }

    async Task<bool> ExportBeforeClose()
    {
        Prompt(false);
        if (string.IsNullOrWhiteSpace(Destination.Text)) {
            Status.Text = "Enter an output folder and export before closing.";
            Destination.Focus(FocusState.Programmatic);
            return false;
        }
        await Save();
        if (photos.Any(p => p.Dirty)) return false;
        return PrepareClose();
    }

    bool Clean()
    {
        if (!ownsLibrary) return true;
        try { Directory.Delete(Library, true); ownsLibrary = false; return true; }
        catch (IOException) { return false; }
        catch (UnauthorizedAccessException) { return false; }
    }

    void BeginSession()
    {
        var parent = Directory.GetParent(Library)!;
        if (!Path.IsPathFullyQualified(parent.FullName) || parent.FullName.StartsWith('\\') ||
            new DriveInfo(parent.Root.FullName).DriveType != DriveType.Fixed) throw new IOException();
        string part = parent.Root.FullName;
        foreach (var name in parent.FullName[part.Length..].Split('\\')) {
            part = Path.Combine(part, name);
            if (File.GetAttributes(part).HasFlag(FileAttributes.ReparsePoint)) throw new IOException();
        }
        if (Directory.Exists(Library)) throw new IOException();
        Directory.CreateDirectory(Library);
        ownsLibrary = true;
    }

    void Stop()
    {
        if (!busy || stopping || !ownsLibrary) return;
        stopping = true;
        deadline?.CancelAfter(TimeSpan.FromSeconds(3));
        Cancel.IsEnabled = false;
        Status.Text = "Stopping after the current step…";
        foreach (var name in new[]{"stop", "images.cancel"}) {
            try { File.Create(Path.Combine(Library,name)).Dispose(); }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) {
                markerFailed = true;
                Status.Text = "Could not signal cancellation. Stopping the worker within three seconds…";
            }
        }
    }

    async Task Run(string action, object request, Action success, string failure)
    {
        if (busy) return;
        busy = true;
        stopping = false;
        markerFailed = false;
        using var limit = new CancellationTokenSource();
        deadline = limit;
        Control[] controls = [Folder, Import, Classify, Files, Search, Copies, Caption, Tags, Alt, Reviewed, Destination, Export];
        foreach (var control in controls) control.IsEnabled = false;
        Status.Text = action switch { "Caption" => "Generating a provisional caption…", "Export" => "Checking reviewed files…",
            "Classify" => "Importing and classifying images…", _ => "Reading images…" };
        Cancel.Visibility = Visibility.Visible;
        Cancel.IsEnabled = true;
        try {
            if (photos.Length == 0) BeginSession();
            var info = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "PowerShell", "7", "pwsh.exe")) {
                WorkingDirectory = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory,"../../..")),
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true,
                RedirectStandardOutput = true, RedirectStandardError = true, StandardInputEncoding = new UTF8Encoding(false),
                StandardOutputEncoding = Encoding.UTF8
            };
            var script = action == "SmokeHang" ? "hang-test.ps1" : "batch.ps1";
            foreach (var s in new[]{"-NoProfile","-NonInteractive","-File",script,action,session.ToString()}) info.ArgumentList.Add(s);
            using var worker = Process.Start(info)!;
            // batch.ps1 waits for stdin before spawning children. Attach before releasing it.
            using var job = WorkerJob.Attach(worker);
            using var terminate = limit.Token.Register(job.Dispose);
            var stdout = worker.StandardOutput.ReadToEndAsync();
            var stderr = worker.StandardError.ReadToEndAsync();
            try { await worker.StandardInput.WriteAsync(JsonSerializer.Serialize(request)); }
            finally { worker.StandardInput.Close(); await worker.WaitForExitAsync(); }
            await Task.WhenAll(stdout,stderr);
            if (action == "Export" && !stopping && worker.ExitCode != 0)
                failure = ExportFailure(worker.ExitCode, stdout.Result.Trim());
            if (worker.ExitCode != 0 || (stopping && action != "Export")) throw new IOException();
            success();
        } catch (Exception) {
            Status.Text = !stopping ? failure : limit.IsCancellationRequested
                ? "Cancelled. Worker tree stopped. Edits kept. Check for a late export or temporary files."
                : "Cancelled. No new results applied.";
        }
        finally {
            deadline = null;
            if (ownsLibrary) {
                foreach (var name in new[]{"stop", "images.cancel", "images.lock"}) {
                    try { File.Delete(Path.Combine(Library,name)); }
                    catch (Exception) { Status.Text += " Check temporary storage before retrying."; }
                }
                if (photos.Length == 0 && !Clean()) Status.Text = "Close this window to retry temporary cleanup.";
            }
            busy = false;
            Cancel.Visibility = Visibility.Collapsed;
            foreach (var control in controls) control.IsEnabled = true;
            UpdateReview();
        }
    }

    Photo[] Index() => JsonSerializer.Deserialize<Catalog>(File.ReadAllText(Path.Combine(Library,"images.json")))!.Images;
    Task LoadBatch() => Run(Classify.IsChecked == true ? "Classify" : "Manual", new {Folder=Folder.Text.Trim()}, () => {
        photos = Index().OrderBy(p => p.Names).ToArray();
        StartPanel.Visibility = Visibility.Collapsed;
        Batch.Visibility = Visibility.Visible;
        Status.Text = $"Imported {photos.Sum(p => p.Paths.Length)} files. Edits last until you close this window.";
        Filter();
    }, "Import failed. Check the folder, file limits and temporary storage. For missing models, turn off classification and retry.");

    Task Suggest()
    {
        var photo = current!;
        return Run("Caption", new {photo.Id,Path=photo.Paths[0]}, () => {
            photo.ProvisionalCaption = Index().Single(p => p.Id == photo.Id).ProvisionalCaption;
            ShowGuess(photo);
            Status.Text = "Caption ready. Check for invented or missing details. Your edits are unchanged.";
        }, "Caption unavailable. Check the original and local assets, or describe the image manually.");
    }

    Task Save() => Run("Export", new {Folder=Destination.Text.Trim(), Reviews=photos.Where(p => p.Approved).Select(p => new {
        p.Id, Alt=p.Alt.Trim(), Tags=p.Tags.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries).Distinct(StringComparer.OrdinalIgnoreCase)
    })}, () => {
        foreach (var p in photos.Where(p => p.Approved)) p.Dirty = false;
        Status.Text = photos.Any(p => p.Dirty) ? "Saved alt-text.json. Unreviewed edits are still open." : "Saved alt-text.json in the output folder.";
    }, "Cannot export. Check temporary storage and retry.");

    static string ExportFailure(int code, string name) => code switch {
        10 => $"Source changed: {name}. Restore the original bytes or reopen and review the new image.",
        11 => $"Source missing: {name}. Restore it to the original folder and retry.",
        12 => $"Cannot read source: {name}. Check access and retry.",
        13 => "Cannot export. Choose an existing writable local output folder outside the checkout.",
        14 => "Cannot export. alt-text.json already exists. Choose another output folder.",
        _ => "Cannot export. Check temporary storage and retry."
    };

    void Filter()
    {
        var keep = current;
        var visible = photos.Where(p => (Copies.IsChecked != true || p.Paths.Length > 1) && p.Matches(Search.Text.Trim())).ToArray();
        Count.Text = visible.Length == 0 ? "No matches. Clear the filters." : $"{visible.Length} of {photos.Length} unique images";
        Files.ItemsSource = visible;
        Files.SelectedItem = visible.FirstOrDefault(p => p == keep) ?? visible.FirstOrDefault();
        SelectPhoto();
    }

    void SelectPhoto()
    {
        current = null;
        Preview.Source = null;
        Editor.Visibility = Visibility.Collapsed;
        if (Files.SelectedItem is not Photo photo) return;
        try {
            using var stream = File.OpenRead(Path.Combine(Library,photo.Id+".png"));
            using var source = stream.AsRandomAccessStream();
            var bitmap = new BitmapImage();
            bitmap.SetSource(source);
            Preview.Source = bitmap;
        } catch (Exception) { Status.Text = "Preview unavailable. Reopen the batch to retry."; return; }
        Names.Text = photo.Names;
        Labels.Text = photo.MobileNet.Length == 0 ? "Not classified" : "MobileNet guesses: " + string.Join(" · ", photo.MobileNet);
        ShowGuess(photo);
        Alt.Text = photo.Alt;
        Tags.Text = photo.Tags;
        current = photo;
        Editor.Visibility = Visibility.Visible;
        UpdateReview();
    }

    void ShowGuess(Photo p) => Guess.Text = p.ProvisionalCaption is null ? "Only your own text and tags are exported." : "Provisional caption: " + p.ProvisionalCaption;
    void Edit()
    {
        if (current == null || (current.Alt == Alt.Text && current.Tags == Tags.Text)) return;
        current.Alt = Alt.Text;
        current.Tags = Tags.Text;
        current.Approved = false;
        current.Dirty = true;
        UpdateReview();
    }
    void Approve()
    {
        if (current != null) {
            current.Approved = Reviewed.IsChecked == true && !string.IsNullOrWhiteSpace(current.Alt);
            current.Dirty = true;
        }
        UpdateReview();
    }
    void UpdateReview()
    {
        Reviewed.IsChecked = current?.Approved == true;
        Reviewed.IsEnabled = !busy && !string.IsNullOrWhiteSpace(current?.Alt);
        int count = photos.Count(p => p.Approved);
        Summary.Text = $"{count} of {photos.Length} reviewed · {photos.Where(p => p.Approved).Sum(p => p.Paths.Length)} files";
        Export.IsEnabled = !busy && count > 0;
    }
}
