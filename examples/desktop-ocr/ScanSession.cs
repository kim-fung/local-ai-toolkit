using System;
using System.Threading;
using System.Threading.Tasks;

namespace DesktopOcr;

public enum ScanState { NoImage, Ready, Reading, Success, Empty, Cancelled, InvalidImage, Unavailable, LanguageUnavailable, Failed }
public sealed class LanguageUnavailableException : Exception;
public sealed class OcrUnavailableException : Exception;
public sealed class ImageTooLargeException : Exception;
public sealed record GrayImage(int Width, int Height, ReadOnlyMemory<byte> Pixels)
{
    public static bool Fits(int width, int height) =>
        width is > 0 and <= 4096 && height is > 0 and <= 4096 && width * height <= 8 * 1024 * 1024;
}

// One per view. Call on its dispatcher; await resumes on the same context.
public sealed class ScanSession(Func<GrayImage, string, CancellationToken, Task<string>> recognize)
{
    private GrayImage? selected;
    private CancellationTokenSource? active;

    public ScanState State { get; private set; }
    public string? Text { get; private set; }
    public bool CanCopy => State == ScanState.Success;

    public void Replace(int width, int height, ReadOnlySpan<byte> pixels)
    {
        Clear();
        if (!GrayImage.Fits(width, height) || pixels.Length != width * height)
        {
            State = ScanState.InvalidImage;
            return;
        }
        selected = new(width, height, pixels.ToArray());
        State = ScanState.Ready;
    }

    public void Clear()
    {
        Cancel();
        selected = null;
        Text = null;
        State = ScanState.NoImage;
    }

    public void Cancel()
    {
        if (active is not { } attempt) return;
        active = null; // invalidate before cancellation callbacks can complete the task
        State = ScanState.Cancelled;
        attempt.Cancel();
    }

    public async Task ReadAsync(string language)
    {
        if (selected is null || active != null) return;
        using var attempt = new CancellationTokenSource();
        active = attempt;
        Text = null;
        State = ScanState.Reading;
        string? result = null;
        ScanState next;
        try
        {
            result = await recognize(selected, language, attempt.Token);
            next = string.IsNullOrWhiteSpace(result) ? ScanState.Empty : ScanState.Success;
        }
        catch (LanguageUnavailableException) { next = ScanState.LanguageUnavailable; }
        catch (OcrUnavailableException) { next = ScanState.Unavailable; }
        catch (ImageTooLargeException) { next = ScanState.InvalidImage; }
        catch (OperationCanceledException) { next = ScanState.Cancelled; }
        catch (Exception) { next = ScanState.Failed; }

        // Success and failure both belong only to the attempt that started them.
        if (active != attempt) return;
        active = null;
        State = next;
        Text = CanCopy ? result : null;
    }
}
