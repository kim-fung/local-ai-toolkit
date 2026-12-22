using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class StudioWindow
{
    async void Smoke(object sender, RoutedEventArgs args)
    {
        Import.Loaded -= Smoke;
        string stage = "setup";
        var dir = AppContext.BaseDirectory;
        void Check(bool condition, [System.Runtime.CompilerServices.CallerLineNumber] int line = 0)
        {
            if (!condition) {
                stage += $" line {line}, visible {Files.Items.Count}, copies {current?.Paths.Length}, labels {current?.MobileNet.Length}, text length {current?.Alt.Length}";
                throw new InvalidOperationException();
            }
        }
        try {
            var commands = Environment.GetCommandLineArgs();
            var root = Path.Combine(Path.GetTempPath(),"windows-local-ai","studio-test-"+Guid.Parse(commands[2]));
            bool live = commands.Contains("--local");
            stage = "empty folder";
            Folder.Text = root;
            await LoadBatch();
            Check(Status.Text.StartsWith("Import failed") && !ownsLibrary && Import.IsEnabled);
            stage = "cancel";
            Folder.Text = Path.Combine(root,"drawings");
            var pending = LoadBatch();
            Check(!Import.IsEnabled && Cancel.IsEnabled);
            Stop();
            await pending;
            Check(Status.Text.StartsWith("Cancelled") && !ownsLibrary);
            stage = "import";
            Classify.IsChecked = live;
            await LoadBatch();
            Check(photos.Length == 2 && Preview.Source != null && !Export.IsEnabled);
            stage = "duplicates";
            Copies.IsChecked = true;
            Filter();
            Check(Files.Items.Count == 1 && current!.Paths.Length == 2);
            Check(current!.MobileNet.Length == (live ? 5 : 0));
            Alt.Text = "Draft";
            Reviewed.IsChecked = true;
            Approve();
            Check(Export.IsEnabled);
            Alt.Text = "An ivory clock with black hands pointing to ten and two.";
            Tags.Text = "clock, workshop, Clock";
            await Task.Delay(100);
            Check(!Export.IsEnabled);
            stage = "search";
            Copies.IsChecked = false;
            Search.Text = "not found";
            await Task.Delay(100);
            Check(current == null && Preview.Source == null);
            Search.Text = "WORKSHOP";
            await Task.Delay(100);
            Check(Files.Items.Count == 1 && Alt.Text.StartsWith("An ivory"));
            stage = "cancel close with draft";
            Check(!MayClose() && ClosePanel.Visibility == Visibility.Visible && !SaveBeforeClose.IsEnabled);
            Prompt(false);
            Check(current!.Dirty && Alt.Text.StartsWith("An ivory") && ownsLibrary);
            stage = "hung worker and failed marker";
            string marker = Path.Combine(Library,"stop"), childFile = Path.Combine(Library,"images.lock");
            Directory.CreateDirectory(marker);
            var hung = Run("SmokeHang", new {}, () => throw new InvalidOperationException(), "unexpected completion");
            for (int i=0; i<100 && !File.Exists(childFile); i++) await Task.Delay(50);
            using (var child = Process.GetProcessById(int.Parse(File.ReadAllText(childFile)))) {
                Check(!child.HasExited && !MayClose() && stopping && markerFailed);
                Directory.Delete(marker);
                await hung.WaitAsync(TimeSpan.FromSeconds(7));
                Check(child.WaitForExit(1500) && Status.Text.Contains("Worker tree stopped") && !File.Exists(childFile));
            }
            Check(!busy && current.Dirty && Alt.Text.StartsWith("An ivory") && Tags.Text.Contains("workshop"));
            if (live) {
                stage = "models";
                Check(Labels.Text.Contains("clock",StringComparison.OrdinalIgnoreCase));
                await Suggest();
                Check(!string.IsNullOrWhiteSpace(current!.ProvisionalCaption) && Alt.Text.StartsWith("An ivory") && !Export.IsEnabled);
            }
            stage = "review and export";
            Reviewed.IsChecked = true;
            Approve();
            Search.Text = "";
            await Task.Delay(100);
            stage = "failed export on close";
            Destination.Text = Path.Combine(root,"absent");
            Check(!MayClose() && SaveBeforeClose.IsEnabled && !await ExportBeforeClose());
            Check(Status.Text.Contains("writable") && current!.Dirty && current.Approved && ownsLibrary);
            stage = "mixed draft and approved";
            var clock = current!;
            Files.SelectedItem = photos.Single(p => p.Paths.Length == 1);
            Tags.Text = "draft";
            var draft = current!;
            Files.SelectedItem = clock;
            Destination.Text = root;
            Check(!MayClose() && !await ExportBeforeClose());
            Check(Status.Text.StartsWith("Saved") && !clock.Dirty && draft.Dirty && ownsLibrary);
            Destination.Text = "";
            await Capture("studio.png");
            stage = "no overwrite";
            Destination.Text = root;
            await Save();
            Check(Status.Text.Contains("already exists"));
            Destination.Text = "";
            AppWindow.Resize(new Windows.Graphics.SizeInt32(620,850));
            await Capture("narrow.png");
            stage = "discard or close after export";
            Check(!MayClose());
            await Capture("close.png");
            if (live) {
                Prompt(false);
                Files.SelectedItem = draft;
                Alt.Text = "Green rectangle.";
                Reviewed.IsChecked = true;
                Approve();
                Destination.Text = Directory.CreateDirectory(Path.Combine(root,"final")).FullName;
                Check(!MayClose() && await ExportBeforeClose() && !ownsLibrary && closing);
            } else {
                Check(DiscardChanges() && !ownsLibrary && closing);
            }
            Environment.ExitCode = 0;
        } catch (Exception ex) {
            File.WriteAllText(Path.Combine(dir,"failure.txt"),$"{stage}: {ex.GetType().Name}");
        } finally { Clean(); closing = true; Close(); }
    }

    async Task Capture(string name)
    {
        await Task.Delay(400);
        var image = new RenderTargetBitmap();
        await image.RenderAsync(Content);
        var pixels = await image.GetPixelsAsync();
        var data = new byte[pixels.Length];
        using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(data);
        using var file = File.Create(Path.Combine(AppContext.BaseDirectory,name));
        using var output = file.AsRandomAccessStream();
        var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, output);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied,
            (uint)image.PixelWidth, (uint)image.PixelHeight, 96,96,data);
        await encoder.FlushAsync();
    }
}
