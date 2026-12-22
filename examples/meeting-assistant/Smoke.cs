using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class MeetingWindow
{
    async void Smoke(object sender, RoutedEventArgs args)
    {
        Open.Loaded -= Smoke;
        string stage = "sample";
        void Check(bool ok) { if (!ok) throw new InvalidOperationException(); }
        try
        {
            await Task.Delay(400);
            Check(bodies[0].Text.Contains("pilot") && bodies[1].Text.Contains("Tuesday") &&
                bodies[2].Text.Contains("shift?") && bodies[3].Text.Contains("Friday"));
            await Capture("meeting");
            stage = "search";
            Query.Text = "nonexistent";
            Search();
            Check(Status.Text.StartsWith("No match"));
            Query.Text = "friday";
            Search();
            Check(Editor.SelectedText == "Friday");
            stage = "edits";
            Editor.SelectedText = "Thursday";
            await Task.Delay(150);
            Check(bodies[3].Text.Contains("Thursday"));
            stage = "cancel import";
            Import();
            Check(pending == Pending.Import && Dirty && Editor.IsReadOnly);
            await Capture("unsaved");
            CancelPending();
            Check(Editor.Text.Contains("Thursday") && Dirty && !Editor.IsReadOnly);
            stage = "cancel native close";
            using var process = System.Diagnostics.Process.GetCurrentProcess();
            Check(process.CloseMainWindow());
            await Task.Delay(350);
            Check(pending == Pending.Close && Dirty);
            CancelPending();
            Check(Dirty && Editor.Text.Contains("Thursday"));
            stage = "failed import after discard";
            Filename.Text = "../sample.txt";
            Import();
            ContinuePending(false);
            Check(Status.Text.StartsWith("Not imported") && Editor.Text.Contains("Thursday") && Dirty);
            stage = "export then import";
            Filename.Text = "sample.txt";
            Import();
            var path = Path.Combine(Cache(), ContinuePending(true)!);
            Check(!Dirty && Editor.Text.Contains("Friday"));
            var md = File.ReadAllText(path);
            Check(md.Contains("## Transcript") && md.Contains("Thursday") && md.Contains("[00:00:46]"));
            File.Delete(path);
            stage = "invalid";
            Editor.Text = "[00:01:00] Opening\r[00:00:05] Earlier";
            await Task.Delay(150);
            Check(!Save.IsEnabled && bodies.All(b => b.Text == ""));
            await Capture("invalid");
            stage = "failed export blocks close and import";
            var invalid = Editor.Text;
            foreach (var action in new[] { Pending.Close, Pending.Import })
            {
                Check(NeedsConfirmation(action));
                Check(ContinuePending(true) == null && Status.Text.StartsWith("Not saved"));
                Check(Dirty && Editor.Text == invalid && !Editor.IsReadOnly && pending == Pending.None);
            }
            Editor.Text = "";
            await Task.Delay(150);
            Check(!Save.IsEnabled);
            stage = "recovery";
            Query.Text = "";
            Filename.Text = "sample.txt";
            Import();
            Check(pending == Pending.Import);
            ContinuePending(false);
            Check(!Dirty && Save.IsEnabled && bodies[3].Text.Contains("Friday"));
            var command = Environment.GetCommandLineArgs();
            var actual = Array.IndexOf(command, "--actual");
            if (actual >= 0)
            {
                stage = "speech";
                Filename.Text = command[actual + 1];
                Import();
                Check(Editor.Text.Contains("library", StringComparison.OrdinalIgnoreCase) &&
                    bodies[3].Text.Contains("Friday") && bodies[2].Text.Contains("books"));
                await Capture("speech");
            }
            AppWindow.Resize(new Windows.Graphics.SizeInt32(560, 740));
            await Capture("narrow");
            Check(Microsoft.UI.Xaml.Controls.Grid.GetRow(Draft) == 1);
            stage = "discard and close";
            Editor.Text += " unsaved";
            Check(NeedsConfirmation(Pending.Close));
            Environment.ExitCode = 0;
            ContinuePending(false);
        }
        catch (Exception ex)
        {
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory, "failure.txt"), $"{stage}: {ex.GetType().Name}");
            Environment.ExitCode = 1;
            baseline = Editor.Text;
            pending = Pending.None;
            Close();
        }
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
