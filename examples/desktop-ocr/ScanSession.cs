using System;
using System.Threading;
using System.Threading.Tasks;

namespace DesktopOcr;

public enum ScanState { NoImage, Ready, Reading, Success, Empty, Cancelled, InvalidImage, Unavailable, LanguageUnavailable, Failed }
public sealed class LanguageUnavailableException : Exception;
public sealed class OcrUnavailableException : Exception;
public sealed record GrayImage(int Width, int Height, ReadOnlyMemory<byte> Pixels)
{
    public static bool Fits(int width, int height) => false;
}

public sealed class ScanSession
{
    public ScanSession(Func<GrayImage, string, CancellationToken, Task<string>> recognize) { }
    public ScanState State { get; private set; }
    public string? Text { get; private set; }
    public bool CanCopy => State == ScanState.Success;
    public void Replace(int width, int height, ReadOnlySpan<byte> pixels) { }
    public void Cancel() { }
    public void Clear() { }
    public Task ReadAsync(string language) => Task.CompletedTask;
}
