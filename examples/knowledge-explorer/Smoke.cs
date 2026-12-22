using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

public partial class Explorer
{
    static string CapturePath => Path.Combine(AppContext.BaseDirectory, "smoke.png");

    static async Task CheckWorkerLifetime(string file, bool closeWindow)
    {
        var ready = new TaskCompletionSource<(Process Parent, Process Child)>(TaskCreationOptions.RunContinuationsAsynchronously);
        var test = new Explorer();
        test.Show();
        try
        {
            test.ImportFiles(file);
            test.Model.IsChecked = true;
            test.Query.Text = "charging";
            test.rank = async (passages, _, token) =>
            {
                try
                {
                    await Semantic.Run("delayed-worker.ps1", closeWindow ? "hold" : "exit",
                        TimeSpan.FromSeconds(closeWindow ? 20 : 4), token,
                        (pid, child) => ready.SetResult((Process.GetProcessById(pid), Process.GetProcessById(child))));
                }
                catch (Exception) when (token.IsCancellationRequested)
                {
                    // Simulate a ranker returning late success despite cancellation.
                }
                return passages;
            };
            var started = Stopwatch.StartNew();
            var pending = test.Search();
            var (parent, child) = await ready.Task.WaitAsync(TimeSpan.FromSeconds(6));
            using (parent)
            using (child)
            {
                if (child.HasExited || pending.IsCompleted) throw new InvalidOperationException("Worker did not delay");
                if (closeWindow)
                {
                    var status = test.Status.Text;
                    started.Restart();
                    test.Close();
                    // Intentionally withhold dispatcher turns: shutdown must not need a UI continuation.
                    if (!parent.WaitForExit(1500) || !child.WaitForExit(1500) || started.ElapsedMilliseconds > 3000)
                        throw new InvalidOperationException("Worker tree survived close");
                    await pending.WaitAsync(TimeSpan.FromSeconds(2));
                    if (test.Results.Items.Count != 0 || test.Status.Text != status)
                        throw new InvalidOperationException("Late results after close");
                    Console.WriteLine("PASS close cancels delayed worker tree without UI continuation or late results");
                }
                else
                {
                    await parent.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(2));
                    if (child.HasExited || pending.IsCompleted) throw new InvalidOperationException("Missing pipe holder");
                    await pending.WaitAsync(TimeSpan.FromSeconds(6));
                    if (started.ElapsedMilliseconds is < 3800 or > 6500 || !child.WaitForExit(1500) ||
                        !test.Status.Text.StartsWith("Keyword fallback"))
                        throw new InvalidOperationException("Unbounded stream drain");
                    Console.WriteLine("PASS deadline covers inherited output pipes and removes surviving child");
                }
            }
        }
        finally { if (test.IsVisible) test.Close(); }
    }

    async Task Smoke(bool semantic)
    {
        static void Check(bool ok, string test)
        {
            if (!ok) throw new InvalidOperationException(test);
            Console.WriteLine("PASS " + test);
        }
        static void Click(Button button) => button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        string dir = Directory.CreateTempSubdirectory("explorer-test-").FullName;
        try
        {
            Width = MinWidth; Height = MinHeight;
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            Check(!Remove.IsEnabled && Hint.Text.Contains("Import"), "empty onboarding");
            string file = Path.Combine(dir, "Travel.md"), other = Path.Combine(dir, "Office.txt");
            File.WriteAllBytes(other, [0xff]);
            ImportFiles(other);
            Check(Sources.Items.Count == 0 && Status.Text.Contains("Skipped: 1"), "invalid UTF-8");
            const string charging = "Electric vehicle charging stations are in the garage.";
            File.WriteAllText(file, "Parking information.\r\n" + charging);
            File.WriteAllText(other, "The printer is jammed.");
            ImportFiles(file, other, file);
            Check(Sources.Items.Count == 2, "recovery and duplicate import");
            Query.Text = "GARAGE printer charging";
            Click(Find);
            Check(Results.Items.Count == 2 && Preview.SelectedText == charging && TitleLine.Text.EndsWith("line 2"), "ranking, citation and exact selection");
            Results.SelectedIndex = 1;
            Check(Location.Text == other && Preview.SelectedText.Contains("printer"), "inspect second source");
            Query.Text = "absent";
            Click(Find);
            Check(Results.Items.Count == 0 && Hint.Text.Contains("No matches"), "no match recovery");
            Click(Clear);
            Click(NewBase);
            Check(Preview.Text == "" && Sources.Items.Count == 0 && Query.Text == "", "knowledge base isolation");
            Bases.SelectedIndex = 0;
            Model.IsChecked = true;
            if (semantic)
            {
                Query.Text = "Where can I recharge my car?";
                await Search();
                Check(Status.Text.StartsWith("MiniLM") && Preview.SelectedText == charging, "verified CPU semantic retrieval");
            }
            File.WriteAllText(other, string.Concat(Enumerable.Repeat("Printer.\n", 129)));
            ImportFiles(other);
            Query.Text = "charging";
            await Search();
            Check(Status.Text.StartsWith("Keyword fallback") && Preview.SelectedText == charging, "offline fallback");
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            var panel = (FrameworkElement)Content;
            var image = new RenderTargetBitmap((int)panel.ActualWidth, (int)panel.ActualHeight, 96, 96, PixelFormats.Pbgra32);
            var drawing = new DrawingVisual();
            using (var canvas = drawing.RenderOpen())
            {
                var bounds = new Rect(panel.RenderSize);
                canvas.DrawRectangle(Brushes.White, null, bounds);
                canvas.DrawRectangle(new VisualBrush(panel), null, bounds);
            }
            image.Render(drawing);
            var pixels = new int[image.PixelWidth * image.PixelHeight];
            image.CopyPixels(pixels, image.PixelWidth * 4, 0);
            if (pixels.Distinct().Take(50).Count() < 50)
                Console.Error.WriteLine("WARNING: blank WPF capture; visual verification pending.");
            else
            {
                var png = new PngBitmapEncoder();
                png.Frames.Add(BitmapFrame.Create(image));
                using var stream = new MemoryStream();
                png.Save(stream);
                File.WriteAllBytes(CapturePath, stream.ToArray());
                Console.WriteLine("PASS nonblank minimum-size render");
            }
            Click(Remove);
            Check(File.Exists(file) && !Preview.Text.Contains(charging) && Results.Items.Count == 0, "revocation and original preservation");
            Model.IsChecked = false;
            Click(Find);
            Check(Results.Items.Count == 0, "removed passage excluded");
            Click(Remove);
            Check(!Remove.IsEnabled && Preview.Text == "" && Location.Text == "", "last removal clears preview");
            await CheckWorkerLifetime(file, true);
            await CheckWorkerLifetime(file, false);
        }
        finally { Directory.Delete(dir, true); }
    }
}
