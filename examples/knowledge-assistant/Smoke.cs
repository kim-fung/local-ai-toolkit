using System;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class DeskWindow
{
    async Task Smoke(string root, bool local)
    {
        const string fact = "The garden workshop is in Maple Hall.";
        const string q = "Where is the garden workshop?";
        var file = Path.Combine(root, "Events.md");
        var notes = Path.Combine(root, "Schedule.txt");
        void Check(bool ok, string step) { if (!ok) throw new InvalidOperationException(step); }
        try
        {
            Check(!Directory.Exists(root) && !Ask.IsEnabled, "opt-in");
            Check(NameInput.Focus(FocusState.Keyboard) && AutomationProperties.GetName(Question).Length > 0 &&
                AutomationProperties.GetName(Preview).Length > 0 && Ask.IsTabStop, "keyboard and names");
            await Capture("empty");
            NameInput.Text = "Field notes";
            await Edit(Add);
            Check(Directory.Exists(root), "create");
            PathInput.Text = Path.Combine(root, "unsupported.pdf");
            await Edit(ImportFile);
            Check(Status.Text.StartsWith("Not saved") && !Ask.IsEnabled, "reject PDF");
            File.WriteAllText(file, "Events.\r\n" + fact);
            File.WriteAllText(notes, "The garden workshop starts at noon.");
            PathInput.Text = file;
            await Edit(ImportFile);
            PathInput.Text = file;
            await Edit(ImportFile);
            Check(Status.Text.StartsWith("Duplicate"), "duplicate");
            PathInput.Text = notes;
            await Edit(ImportFile);
            Check(Current.Files.Length == 2 && Ask.IsEnabled, "recovery");
            NameInput.Text = "Other";
            await Edit(Add);
            Check(!Ask.IsEnabled && (await vault.Load()).Length == 2, "independent libraries");
            Libraries.SelectedIndex = 0;
            // A conflict must not disappear just because one file is briefly locked.
            var conflict = Path.Combine(root, "Correction.txt");
            File.WriteAllText(conflict, "The garden workshop is in Cedar Hall.");
            var disputed = Current.Import(conflict);
            bool invalidated = false;
            using (File.Open(conflict, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
            {
                try { await disputed.Search(q, false, CancellationToken.None); }
                catch (Notice n) when (n.Message.StartsWith("File changed or missing")) { invalidated = true; }
            }
            var (_, restored) = await disputed.Search(q, false, CancellationToken.None);
            Check(restored.Count(h => h.Supports(q)) == 2, "conflict after recovery");
            PathInput.Text = conflict;
            await Edit(ImportFile);
            Question.Text = q;
            using (File.Open(conflict, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
                await Search();
            Check(Status.Text.StartsWith("File changed or missing") && Answer.Text == "" && hits.Length == 0 &&
                Current.History.Length == 0 && Ask.IsEnabled, "incomplete search discarded");
            await Search();
            Check(Status.Text.StartsWith("No single") && Answer.Text == "" && hits.Count(h => h.Supports(q)) == 2,
                "retry refuses conflicting facts");
            await Edit(() => Replace(Current.Remove(2), "Removed"));
            Question.Text = "Where is the ocean workshop?";
            await Search();
            Check(Status.Text.StartsWith("No single") && Answer.Text == "", "refusal");
            Hybrid.IsChecked = Generate.IsChecked = local;
            Question.Text = q;
            var pending = Search();
            request!.Cancel();
            await pending;
            Check(Status.Text.StartsWith("Cancelled"), "cancel");
            await Search();
            Check(Answer.Text == fact && Citation.Text.Contains("[8, 45)") && Preview.SelectedText == fact,
                "span: " + Status.Text);
            var loaded = (await vault.Load())[0];
            Check(loaded.History.First() == q && (!local || loaded.Files[0].Entries[1].Vector?.Length == 384 &&
                hits[Results.SelectedIndex].Meaning > .3 && Status.Text.StartsWith("Qwen")), "model and storage");
            await Capture("answer");
            Check(Answer.Text == fact && Evidence.Visibility == Visibility.Visible && Sources.SelectedIndex == 0, "rendered answer");
            Results.SelectedIndex = Array.FindIndex(hits, h => h.Doc.File.Path == notes);
            Check(Sources.SelectedIndex == 1 && Answer.Text == "" && Preview.SelectedText.EndsWith("noon."), "inspect second source");
            Question.Text = "another question";
            await Task.Delay(100);
            Check(Answer.Text == "", "question edit");
            Hybrid.IsChecked = Generate.IsChecked = false;
            Question.Text = q;
            await Search();
            File.WriteAllText(file, "# Events\n" + fact);
            Check(!Verify() && Answer.Text == "" && Preview.Text == "", "stale");
            var previous = Current.Files[0].Entries[1];
            PathInput.Text = file;
            await Edit(ImportFile);
            Check(ReferenceEquals(previous.Terms, Current.Files[0].Entries[1].Terms) &&
                ReferenceEquals(previous.Vector, Current.Files[0].Entries[1].Vector) && Current.History.Length == 0, "reuse");
            Hybrid.IsChecked = Generate.IsChecked = false;
            Question.Text = "When does the garden workshop start?";
            await Search();
            Check(Answer.Text.EndsWith("noon."), "time");
            File.Delete(notes);
            Check(!Verify() && Answer.Text == "", "deleted source");
            await Edit(() => Replace(Current.Remove(1), "Removed"));
            var bounded = Current;
            for (int i = 0; i < 13; i++) bounded = bounded.Remember("Question " + i);
            await Edit(() => Replace(bounded, "Bounded"));
            Check((await vault.Load())[0].History.Length == 10 && Current.Files.Length == 1, "bounded");
            await Edit(DeleteShelf);
            await Edit(DeleteShelf);
            Check(File.Exists(file) && !File.Exists(Path.Combine(root, "libraries.v1")) && !Ask.IsEnabled, "delete");
            AppWindow.Resize(new Windows.Graphics.SizeInt32(570, 780));
            await Capture("narrow");
            var rejected = new DeskWindow();
            rejected.Activate();
            bool reopened;
            try
            {
                Check(!rejected.Manage.IsEnabled && rejected.Status.Text.StartsWith("Close the other"), "second window rejected");
                owner.Dispose();
                using var retry = new Mutex(true, "Local\\WindowsLocalAI.KnowledgeAssistant." + Path.GetFileName(root), out reopened);
            }
            finally { rejected.Close(); }
            Check(invalidated && reopened, $"locked snapshot invalidated={invalidated}; reopen with rejected window alive={reopened}");
            Environment.ExitCode = 0;
        }
        catch (Exception ex)
        {
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory, "failure.txt"), ex.ToString());
            Environment.ExitCode = 1;
        }
        finally { Close(); }
    }

    async Task Capture(string name)
    {
        await Task.Delay(350);
        var image = new RenderTargetBitmap();
        await image.RenderAsync(Content);
        var pixels = await image.GetPixelsAsync();
        var data = new byte[pixels.Length];
        using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(data);
        using var file = File.Create(Path.Combine(AppContext.BaseDirectory, name + ".png"));
        using var output = file.AsRandomAccessStream();
        var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, output);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied,
            (uint)image.PixelWidth, (uint)image.PixelHeight, 96, 96, data);
        await encoder.FlushAsync();
    }
}
