using System;
using System.Threading;
using System.Threading.Tasks;

namespace DesktopOcr;

internal enum IdentityStatus { Unknown, Missing, Present }

internal static class IdentityProbe
{
    internal delegate int Query(ref uint length, char[]? buffer);

    internal static IdentityStatus Check(Query query)
    {
        const int insufficientBuffer = 122, noPackage = 15700;
        try
        {
            uint length = 0;
            int status = query(ref length, null);
            if (status == noPackage) return IdentityStatus.Missing;
            // AppModel full names have 30–127 characters, plus the terminating NUL.
            if (status != insufficientBuffer || length is < 31 or > 128) return IdentityStatus.Unknown;

            var buffer = new char[length];
            status = query(ref length, buffer);
            if (status == noPackage) return IdentityStatus.Missing;
            return status == 0 && length == buffer.Length && Array.IndexOf(buffer, '\0') == buffer.Length - 1
                ? IdentityStatus.Present : IdentityStatus.Unknown;
        }
        catch (Exception ex) when (ex is DllNotFoundException or EntryPointNotFoundException or NotSupportedException)
        {
            return IdentityStatus.Unknown;
        }
    }
}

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
    public bool IsBusy => active is not null;
    public bool CanRead => selected is not null && !IsBusy;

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
        if (active is not { IsCancellationRequested: false } attempt) return;
        // Invalidate delivery, not ownership. Only the awaiting reader releases the slot.
        State = ScanState.Cancelled;
        attempt.Cancel();
    }

    public async Task ReadAsync(string language)
    {
        if (selected is null || IsBusy) return;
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

        active = null;
        // A replacement may already be Ready. Never publish even an error from its predecessor.
        if (attempt.IsCancellationRequested) return;
        if (next == ScanState.InvalidImage) selected = null;
        State = next;
        Text = CanCopy ? result : null;
    }
}
