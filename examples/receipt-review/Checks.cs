using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using DesktopOcr;

namespace ReceiptReview;

internal static class Checks
{
    private static void Check(bool passed, string name)
    {
        Console.WriteLine($"{(passed ? "PASS" : "FAIL")} {name}");
        if (!passed) throw new InvalidOperationException(name);
    }

    private static bool Valid(Draft draft)
    {
        draft.Validate(out var receipt);
        return receipt != null;
    }

    internal static async Task Run(Review view, ScanSession scan, IdentityStatus identity)
    {
        var draft = Draft.Parse(Draft.Sample);
        Check(Valid(draft with { Date = "2024-02-29", Total = "19,98", Currency = "EUR" }), "leap day and decimal comma");
        Check(!Valid(draft with { Date = "2025-02-29" }) && !Valid(draft with { Date = "01/02/26" }), "invalid and ambiguous dates");
        Check(!Valid(draft with { Currency = "$" }) && !Valid(draft with { Tax = "-1.48" }) &&
            !Valid(draft with { Total = "19.980" }) && !Valid(draft with { Merchant = "=formula" }), "reject ambiguous or malformed fields");
        Check(!Valid(Draft.Parse(Draft.Sample + "\nTotal 19.98")), "duplicate totals");
        Check(!view.Confirm.IsEnabled && !view.Export.IsEnabled, "practice error blocks export");
        var paper = (BitmapSource)view.Paper.Source;
        var pixels = new byte[paper.PixelWidth * paper.PixelHeight * 4];
        paper.CopyPixels(pixels, paper.PixelWidth * 4, 0);
        Check(pixels[3] == 255 && pixels.Contains((byte)255) && pixels.Contains((byte)0), "opaque sample with ink");
        var root = (FrameworkElement)view.Content;
        Check(root.IsVisible && root.IsArrangeValid && view.Paper.ActualWidth > 0 && view.Export.ActualWidth > 0,
            "live WPF window layout");
        var bitmap = new RenderTargetBitmap((int)root.ActualWidth, (int)root.ActualHeight, 96, 96, PixelFormats.Pbgra32);
        bitmap.Render(root);
        var corner = new byte[4];
        bitmap.CopyPixels(new Int32Rect(10, 10, 1, 1), corner, 4, 0);
        bool captured = corner[3] == 255;
        Console.WriteLine(captured ? "Window captured" : "Window capture unavailable; saving sample only");
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(captured ? bitmap : paper));
        using (var image = File.Create(Path.Combine(AppContext.BaseDirectory, captured ? "window-check.png" : "sample-check.png"))) encoder.Save(image);
        view.Total.Text = "20.00";
        Check(!view.Confirm.IsEnabled && view.Feedback.Text.Contains("19.98"), "mismatch and expected amount");
        view.Total.Text = "19.98";
        view.Confirm.IsChecked = true;
        Check(view.Confirm.IsEnabled && view.Export.IsEnabled, "manual recovery and confirmation");
        await view.ReadSample();
        Console.WriteLine($"Identity: {identity}; scan: {scan.State}");
        Check(view.Total.Text == "19.98" && view.Export.IsEnabled && scan.CanRead &&
            (identity == IdentityStatus.Present || scan.State == ScanState.Unavailable), "identity gate retains edits and retry");
        view.Merchant.Text = "Revised";
        Check(!view.Export.IsEnabled && view.Confirm.IsChecked == false, "edits invalidate consent");

        var recognized = Draft.Sample.ReplaceLineEndings(Environment.NewLine);
        var fake = new ScanSession((image, tag, token) => Task.FromResult(
            image.Pixels.Span.Contains((byte)0) && tag == "en-US" ? recognized : ""));
        var simulated = new Review(fake);
        await simulated.ReadSample();
        Check(simulated.Apply.Visibility == Visibility.Visible && !simulated.Confirm.IsEnabled, "synthetic recognition requires explicit apply");
        simulated.Apply.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        Check(simulated.Confirm.IsEnabled && simulated.Total.Text == "19.98", "apply synthetic result");
        simulated.Merchant.Text = "Manual shop";
        simulated.Date.Text = "2026-01-01";
        simulated.Currency.SelectedItem = "GBP";
        simulated.Subtotal.Text = "10.00";
        simulated.Tax.Text = "2.00";
        simulated.Total.Text = "12.00";
        simulated.Confirm.IsChecked = true;
        foreach (var (reason, text) in new[]
        {
            ("flattened", Draft.Sample.Replace('\n', ' ')),
            ("missing merchant", Draft.Sample[(Draft.Sample.IndexOf('\n') + 1)..]),
            ("missing tax", Draft.Sample.Replace("Tax             1.48\n", "")),
            ("invalid total", Draft.Sample.Replace("19.98", "19.99"))
        })
        {
            recognized = text;
            await simulated.ReadSample();
            simulated.Apply.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            Check(simulated.Merchant.Text == "Manual shop" && simulated.Date.Text == "2026-01-01" &&
                simulated.Currency.SelectedItem as string == "GBP" && simulated.Subtotal.Text == "10.00" &&
                simulated.Tax.Text == "2.00" && simulated.Total.Text == "12.00" && simulated.Export.IsEnabled &&
                simulated.Transcript.Text.ReplaceLineEndings("\n") == text && simulated.Status.Text.Contains("kept"),
                $"{reason} OCR preserves manual fields, confirmation and transcript");
        }
        simulated.Close();

        draft.Validate(out var receipt);
        var path = Path.Combine(AppContext.BaseDirectory, $"{Guid.NewGuid():N}.json");
        receipt!.Save(path);
        try
        {
            bool refused = false;
            try { (receipt with { Total = 0 }).Save(path); } catch (IOException) { refused = true; }
            using var json = JsonDocument.Parse(File.ReadAllBytes(path));
            var fields = json.RootElement.GetProperty("receipt");
            Check(refused && json.RootElement.EnumerateObject().Count() == 2 && json.RootElement.GetProperty("synthetic").GetBoolean()
                && fields.EnumerateObject().Count() == 6 && fields.GetProperty("Total").GetDecimal() == 19.98m
                && fields.GetProperty("Date").GetString() == draft.Date, "structured export and no overwrite");
        }
        finally { File.Delete(path); }
    }
}
