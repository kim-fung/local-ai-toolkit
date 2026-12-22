using System;
using System.Linq;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading;
using System.Threading.Tasks;
using Windows.Foundation.Metadata;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;

namespace DesktopOcr;

public static class WindowsOcr
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int GetCurrentPackageFullName(ref uint length, [Out] char[]? buffer);

    public static Task<string> RecognizeAsync(GrayImage image, string languageTag, CancellationToken token) =>
        Task.Run(async () =>
        {
            if (!GrayImage.Fits(image.Width, image.Height) || image.Pixels.Length != image.Width * image.Height)
                throw new ImageTooLargeException();

            if (IdentityProbe.Check(GetCurrentPackageFullName) != IdentityStatus.Present)
                throw new OcrUnavailableException();

            var engine = OpenEngine(languageTag, image);
            token.ThrowIfCancellationRequested();
            using var bitmap = SoftwareBitmap.CreateCopyFromBuffer(image.Pixels.ToArray().AsBuffer(),
                BitmapPixelFormat.Gray8, image.Width, image.Height, BitmapAlphaMode.Ignore);
            var result = await engine.RecognizeAsync(bitmap).AsTask(token);
            // The aggregate Text property does not promise line separators.
            return string.Join(Environment.NewLine, result.Lines.Select(line => line.Text));
        }, token);

    private static OcrEngine OpenEngine(string tag, GrayImage image)
    {
        try
        {
            const string type = "Windows.Media.Ocr.OcrEngine";
            if (!ApiInformation.IsTypePresent(type) ||
                !ApiInformation.IsMethodPresent(type, "RecognizeAsync"))
                throw new OcrUnavailableException();

            var max = OcrEngine.MaxImageDimension;
            if (image.Width > max || image.Height > max) throw new ImageTooLargeException();
            var language = OcrEngine.AvailableRecognizerLanguages.FirstOrDefault(l =>
                string.Equals(l.LanguageTag, tag, StringComparison.OrdinalIgnoreCase));
            if (language == null || !OcrEngine.IsLanguageSupported(language))
                throw new LanguageUnavailableException();

            var engine = OcrEngine.TryCreateFromLanguage(language);
            if (engine == null) throw new OcrUnavailableException();
            if (!string.Equals(engine.RecognizerLanguage.LanguageTag, tag, StringComparison.OrdinalIgnoreCase))
                throw new LanguageUnavailableException();
            return engine;
        }
        catch (Exception ex) when (ex is not (LanguageUnavailableException or ImageTooLargeException or OcrUnavailableException))
        {
            // Do not expose native messages.
            throw new OcrUnavailableException();
        }
    }
}
