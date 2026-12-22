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
    sealed class Deferred : IProvider
    {
        public readonly TaskCompletionSource<string> Completion = new();
        public CancellationToken Token;
        public Task<string> AnswerAsync(Request request, CancellationToken token)
        {
            Token = token;
            return Completion.Task;
        }
    }

    async void Smoke(object sender, RoutedEventArgs args)
    {
        Find.Loaded -= Smoke;
        string dir = AppContext.BaseDirectory, stage = "providers";
        void Check(bool ok) { if (!ok) throw new InvalidOperationException(); }
        try
        {
            await Task.Delay(200);
            Check(!Local.IsEnabled && Local.Visibility == Visibility.Collapsed);
            Check(AllowModel(false, true, "sample-1.0:7b_q4"));
            Check(!AllowModel(true, true, "sample:7b") && !AllowModel(false, false, "sample:7b"));
            foreach (var invalid in new[] { null, "", "sample", "sample:7b\n", "sample:Cloud", "sample:7b-REMOTE", "cloud-model:7b", "REMOTE.model:7b" })
                Check(!AllowModel(false, true, invalid));
            Task<string> Answer(string kind, string text, Sign? sample = null) =>
                rules.AnswerAsync(new(kind, text, sample), CancellationToken.None);
            Check((await Answer("knowledge", "hours")).Contains("Source: Notice 1"));
            Check(await Answer("search", "box") == Rules.Notices[1]);
            Check(await Answer("search", "two") == Rules.Notices[2]);
            Check(await Answer("search", "  OX\t BLu  ") == Rules.Notices[1]);
            Check((await Answer("search", "printing returns")).StartsWith("No match"));
            Check(await Answer("search", "  ") == "Enter some text");
            Check((await Answer("chat", "returns")).Contains("blue box"));
            Check((await Answer("search", "potato")).StartsWith("No match"));
            foreach (bool exit in new[] { false, true })
            {
                var sample = new Sign(exit);
                Check(await Answer("ocr", "", sample) == (exit ? "EXIT" : "BOOK"));
                Check((await Answer("vision", "", sample)).StartsWith(exit ? "Red" : "Blue"));
                Check((await sample.PngAsync())[0] == 137);
            }
            stage = "initial";
            Check(Status.Text == "Ready" && Find.IsEnabled);
            if (sign is null)
            {
                string original = Question.Text;
                Question.Text = " ";
                await Run(rules);
                Check(Status.Text == "Enter some text");
                if (goal == "search")
                {
                    var misleading = new Deferred();
                    misleading.Completion.SetResult("Printing is in the basement.");
                    Question.Text = "printing returns";
                    await Run(misleading);
                    Check(!misleading.Token.CanBeCanceled && Status.Text == "Local inference unavailable for search");
                    await Run(rules);
                    Check(Result.Text.StartsWith("No match"));
                    Question.Text = "BLUE box";
                    await Run(misleading);
                    Check(!misleading.Token.CanBeCanceled && Status.Text == "Local inference unavailable for search");
                    await Run(rules);
                    Check(Result.Text == Rules.Notices[1]);
                }
                Question.Text = original;
            }
            else
            {
                Sample.SelectedIndex = 1;
                await Run(rules);
                Check(Result.Text.StartsWith(goal == "ocr" ? "EXIT" : "Red"));
                Sample.SelectedIndex = 0;
            }
            stage = "cancel";
            var fake = new Deferred();
            var pending = RunCore(fake);
            Check(Cancel.Visibility == Visibility.Visible && !Find.IsEnabled);
            Reset("Cancelled");
            Check(fake.Token.IsCancellationRequested && Status.Text == "Cancelled");
            stage = "error recovery";
            var failed = new Deferred();
            failed.Completion.SetException(new IOException());
            await RunCore(failed);
            Check(Status.Text == "Provider unavailable" && Find.IsEnabled);
            await Run(rules);
            fake.Completion.SetResult("stale");
            await pending;
            Check(Status.Text == "Built-in result" && Result.Text.Contains(goal switch {
                "knowledge" => "9 am", "chat" => "Hello", "search" => "level two", "vision" => "Blue", _ => "BOOK" }));
            stage = "render";
            await Task.Delay(350);
            Check(!Local.IsEnabled && Local.Visibility == Visibility.Collapsed);
            Check(Status.Text == "Built-in result");
            var edge = Heading.TransformToVisual(Content).TransformPoint(new Windows.Foundation.Point(Heading.ActualWidth, 0));
            Check(edge.X <= Content.ActualSize.X);
            var image = new RenderTargetBitmap();
            await image.RenderAsync(Content);
            var pixels = await image.GetPixelsAsync();
            var data = new byte[pixels.Length];
            using (var reader = DataReader.FromBuffer(pixels)) reader.ReadBytes(data);
            using var file = File.Create(Path.Combine(dir, "smoke.png"));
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
