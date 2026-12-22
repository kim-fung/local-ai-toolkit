using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics.Imaging;
using Windows.Storage.Streams;

namespace Desk;

public sealed partial class GuideWindow
{
    sealed class Race : ISearch
    {
        public readonly TaskCompletionSource<Passage?> Delayed = new();
        public CancellationToken Token;
        public Task<Passage?> FindAsync(Topic topic, bool semantic, CancellationToken token)
        {
            if (!semantic) return new Guide().FindAsync(topic, false, token);
            Token = token;
            return Delayed.Task;
        }
    }

    async void Smoke(object sender, RoutedEventArgs args)
    {
        Find.Loaded -= Smoke;
        var dir = AppContext.BaseDirectory;
        string stage = "initial";
        void Check(bool ok) { if (!ok) throw new InvalidOperationException(); }
        try
        {
            Check(!Cancel.IsEnabled && Find.IsEnabled && Status.Text.Contains("ready"));
            await Search();
            Check(Headline.Text == "Parking garage");
            Questions.SelectedIndex = 3;
            await Search();
            Check(Status.Text.Contains("no match") && Excerpt.Text.Length == 0);
            stage = "late result";
            var provider = new Race();
            var race = new Lookup(provider, Render);
            var first = race.Start(Guide.Topics[0], true);
            Check(Cancel.IsEnabled && !Find.IsEnabled);
            await race.Start(Guide.Topics[1], false);
            Check(provider.Token.IsCancellationRequested);
            provider.Delayed.SetResult(new("Stale", "Discard me"));
            await first;
            Check(Headline.Text == "Travel expenses");
            stage = "error recovery";
            provider = new Race();
            provider.Delayed.SetException(new IOException());
            await new Lookup(provider, Render).Start(Guide.Topics[1], true);
            Check(Status.Text.Contains("unavailable") && Headline.Text.Length == 0 && Find.IsEnabled);
            Questions.SelectedIndex = 0;
            await Search();
            Check(Headline.Text == "Parking garage");
            if (Array.IndexOf(Environment.GetCommandLineArgs(), "--semantic") >= 0)
            {
                stage = "MiniLM";
                Model.IsChecked = true;
                Reset();
                var pending = Search();
                Stop();
                await pending;
                Check(Status.Text.Contains("cancelled") && Headline.Text.Length == 0);
                await Search();
                Check(Status.Text == "MiniLM" && Headline.Text == "Parking garage");
            }
            stage = "render";
            await Task.Delay(350);
            var image = new RenderTargetBitmap();
            await image.RenderAsync(Content);
            var pixels = await image.GetPixelsAsync();
            var data = new byte[pixels.Length];
            using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(data);
            using var file = File.Create(Path.Combine(dir, "guide.png"));
            using var output = file.AsRandomAccessStream();
            var encoder = await BitmapEncoder.CreateAsync(BitmapEncoder.PngEncoderId, output);
            encoder.SetPixelData(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied,
                (uint)image.PixelWidth, (uint)image.PixelHeight, 96, 96, data);
            await encoder.FlushAsync();
            Environment.ExitCode = 0;
        }
        catch (Exception ex)
        {
            File.WriteAllText(Path.Combine(dir, "failure.txt"), $"{stage}: {ex.GetType().Name}");
            Environment.ExitCode = 1;
        }
        finally { Close(); }
    }
}
