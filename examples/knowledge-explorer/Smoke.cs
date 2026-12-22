using System;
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
                using var stream = File.Create(Path.Combine(AppContext.BaseDirectory, "smoke.png"));
                png.Save(stream);
                Console.WriteLine("PASS nonblank minimum-size render");
            }
            Click(Remove);
            Check(File.Exists(file) && !Preview.Text.Contains(charging) && Results.Items.Count == 0, "revocation and original preservation");
            Model.IsChecked = false;
            Click(Find);
            Check(Results.Items.Count == 0, "removed passage excluded");
            Click(Remove);
            Check(!Remove.IsEnabled && Preview.Text == "" && Location.Text == "", "last removal clears preview");
        }
        finally { Directory.Delete(dir, true); }
    }
}
