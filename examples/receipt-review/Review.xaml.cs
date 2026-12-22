using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using DesktopOcr;
using Microsoft.Win32;
using Drawing = System.Drawing;

namespace ReceiptReview;

public partial class Review : Window
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int GetCurrentPackageFullName(ref uint length, [Out] char[]? buffer);

    private readonly IdentityStatus identity = IdentityProbe.Check(GetCurrentPackageFullName);
    private readonly ScanSession scan;

    internal Review(ScanSession session)
    {
        InitializeComponent();
        scan = session;
        Closed += (_, _) => scan.Clear();
        PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape && Stop.IsEnabled) CancelClicked(this, e);
        };
        Currency.ItemsSource = new[] { "USD", "CAD", "EUR", "GBP" };
        foreach (var field in new[] { Merchant, Date, Subtotal, Tax, Total })
            field.TextChanged += (_, _) => Refresh();
        Currency.SelectionChanged += (_, _) => Refresh();
        Confirm.Checked += (_, _) => Export.IsEnabled = true;
        Confirm.Unchecked += (_, _) => Export.IsEnabled = false;
        RenderSample();
        Populate(Draft.Parse(Draft.Sample.Replace("19.98", "19.9B")), "Practice draft");
        Status.Text = "Try classic Windows OCR (en-US), or correct the draft by hand. Reading won’t replace your edits.";
    }

    private void RenderSample()
    {
        const int w = 556, h = 660;
        // Generate opaque pixels independently of WPF desktop composition.
        using var sheet = new Drawing.Bitmap(w, h);
        using (var graphics = Drawing.Graphics.FromImage(sheet))
        using (var font = new Drawing.Font("Consolas", 40, Drawing.GraphicsUnit.Pixel))
        {
            graphics.Clear(Drawing.Color.White);
            var y = 48;
            foreach (var line in Draft.Sample.Split('\n'))
            {
                graphics.DrawString(line, font, Drawing.Brushes.Black, 49, y);
                y += 56;
            }
        }
        using var stream = new MemoryStream();
        sheet.Save(stream, Drawing.Imaging.ImageFormat.Png);
        stream.Position = 0;
        var bitmap = BitmapFrame.Create(stream, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
        Paper.Source = bitmap;
        Paper.ToolTip = Draft.Sample;
        System.Windows.Automation.AutomationProperties.SetHelpText(Paper, Draft.Sample);
        var gray = new FormatConvertedBitmap(bitmap, PixelFormats.Gray8, null, 0);
        var pixels = new byte[w * h];
        gray.CopyPixels(pixels, w, 0);
        scan.Replace(w, h, pixels);
    }

    private void Populate(Draft draft, string source)
    {
        Merchant.Text = draft.Merchant;
        Date.Text = draft.Date;
        Currency.SelectedItem = null;
        Currency.SelectedItem = draft.Currency;
        Subtotal.Text = draft.Subtotal;
        Tax.Text = draft.Tax;
        Total.Text = draft.Total;
        Source.Text = source + " · OCR confidence unavailable";
        Refresh();
    }

    private Draft ReadFields() => new(Merchant.Text.Trim(), Date.Text.Trim(), Currency.SelectedItem as string ?? "",
        Subtotal.Text.Trim(), Tax.Text.Trim(), Total.Text.Trim());

    private static void Announce(TextBlock block, string text)
    {
        block.Text = text;
        UIElementAutomationPeer.FromElement(block)?.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
    }

    private void Refresh()
    {
        Confirm.IsChecked = false;
        Export.IsEnabled = false;
        Outcome.Text = "Only the six fields and a synthetic marker are saved.";
        var message = ReadFields().Validate(out var receipt);
        Confirm.IsEnabled = receipt != null;
        Feedback.Foreground = receipt == null ? Brushes.SaddleBrown : Brushes.DarkSlateGray;
        Announce(Feedback, message);
    }

    private async void ReadClicked(object sender, RoutedEventArgs e) => await ReadSample();

    internal async Task ReadSample()
    {
        if (!scan.CanRead) return;
        var work = scan.ReadAsync("en-US");
        RefreshScan();
        if (Stop.IsEnabled) Stop.Focus();
        await work;
        if (scan.State == ScanState.NoImage) return;
        bool returnFocus = Stop.IsKeyboardFocused;
        RefreshScan();
        if (returnFocus) Read.Focus();
    }

    private void RefreshScan()
    {
        Read.IsEnabled = scan.CanRead;
        Stop.IsEnabled = scan.State == ScanState.Reading;
        Transcript.Text = scan.Text ?? "";
        Transcript.Visibility = Apply.Visibility = scan.CanCopy ? Visibility.Visible : Visibility.Collapsed;
        if (!scan.IsBusy) Read.Content = "_Retry OCR";
        Announce(Status, scan.State switch
        {
            ScanState.Reading => "Reading the sample…",
            ScanState.Cancelled when scan.IsBusy => "Waiting for the scan to stop. You can edit the fields.",
            ScanState.Cancelled => "Scan stopped. Retry or edit the fields.",
            ScanState.Success => "Review the recognized text before replacing your edits.",
            ScanState.Empty => "No text found. Retry or enter the fields manually.",
            ScanState.LanguageUnavailable => "No en-US recognizer available. Edit the fields manually.",
            ScanState.Unavailable when identity == IdentityStatus.Missing => "This app has no package identity. Windows OCR did not run. Edit the draft by hand.",
            ScanState.Unavailable => "Could not verify identity or Windows OCR availability. Edit the draft by hand.",
            _ => "Could not read the sample. Retry or edit the fields."
        });
    }

    private void CancelClicked(object sender, RoutedEventArgs e)
    {
        scan.Cancel();
        RefreshScan();
        Merchant.Focus();
    }

    private void ApplyClicked(object sender, RoutedEventArgs e)
    {
        if (!scan.CanCopy || scan.Text == null) return;
        var candidate = Draft.Parse(scan.Text);
        var message = candidate.Validate(out var receipt);
        if (receipt == null)
        {
            Announce(Status, $"OCR could not replace all fields. Your draft was kept. {message}");
            return;
        }
        Populate(candidate, "Windows OCR draft");
        Announce(Status, "Fields replaced. Check them against the receipt.");
    }

    private void ExportClicked(object sender, RoutedEventArgs e)
    {
        if (Confirm.IsChecked != true) return;
        ReadFields().Validate(out var receipt);
        if (receipt == null) return;
        var dialog = new SaveFileDialog { FileName = "sample-receipt.json", Filter = "JSON (*.json)|*.json",
            DefaultExt = ".json", OverwritePrompt = false, AddToRecent = false };
        try
        {
            if (dialog.ShowDialog(this) != true) return;
            if (!Path.GetExtension(dialog.FileName).Equals(".json", StringComparison.OrdinalIgnoreCase) ||
                Path.GetFileName(dialog.FileName).Contains(':'))
            {
                Announce(Outcome, "Choose a new file ending in .json.");
                return;
            }
            receipt.Save(dialog.FileName);
            Announce(Outcome, "Saved the reviewed receipt as JSON.");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or COMException)
        {
            Announce(Outcome, "Could not save. Choose a new name in a writable folder.");
        }
    }

    [STAThread]
    public static int Main(string[] args)
    {
        var app = new Application();
        var session = new ScanSession(WindowsOcr.RecognizeAsync);
        var view = new Review(session);
        if (args is not (["--check"] or ["--check", "--close-early"])) return app.Run(view);

        // Closing the last window normally exits WPF with zero, even during an await.
        bool completed = false;
        view.ShowActivated = false;
        if (args.Length == 2) view.Loaded += (_, _) => view.Close();
        view.ContentRendered += async (_, _) =>
        {
            try
            {
                await Checks.Run(view, session, view.identity);
                completed = view.IsVisible;
                app.Shutdown(completed ? 0 : 1);
            }
            catch { app.Shutdown(1); }
        };
        var exitCode = app.Run(view);
        return completed ? exitCode : 1;
    }
}
