#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>Transcription of one host-approved image; no file or device access.</summary>
public static class LocalOcr
{
    /// <summary>Return manual text or call one approved local provider (encoded bytes, cancellation). Keep bytes stable until completion.</summary>
    public static async Task<string> ReadAsync(ReadOnlyMemory<byte> image, string? manual = null,
        Func<ReadOnlyMemory<byte>, CancellationToken, Task<string>>? provider = null, CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        if (image.IsEmpty) throw new ArgumentException("Expected image bytes.", nameof(image));
        if ((manual is null) == (provider is null)) throw new ArgumentException("Supply either manual text or a provider.");
        if (provider is null)
        {
            ArgumentException.ThrowIfNullOrWhiteSpace(manual);
            return manual;
        }
        string text = await provider(image, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (string.IsNullOrWhiteSpace(text)) throw new InvalidOperationException("Expected a nonblank transcript.");
        return text;
    }
}
