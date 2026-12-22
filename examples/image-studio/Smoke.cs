using System;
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
            Destination.Text = root;
            await Task.Delay(100);
            await Save();
            Check(Status.Text.StartsWith("Saved"));
            Destination.Text = "";
            await Capture("studio.png");
            stage = "no overwrite";
            Destination.Text = root;
            await Save();
            Check(Status.Text.StartsWith("Cannot export"));
            Destination.Text = "";
            AppWindow.Resize(new Windows.Graphics.SizeInt32(620,850));
            await Capture("narrow.png");
            Check(Clean());
            Environment.ExitCode = 0;
        } catch (Exception ex) {
            File.WriteAllText(Path.Combine(dir,"failure.txt"),$"{stage}: {ex.GetType().Name}");
        } finally { Clean(); Close(); }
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
