#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>One description for an approved encoded image.</summary>
public static class LocalCaption
{
    /// <summary>Call the supplied captioner or return (false, null) when absent.</summary>
    public static async Task<(bool Supported, string? Value)> CaptionAsync(
        ReadOnlyMemory<byte> image,
        Func<ReadOnlyMemory<byte>, CancellationToken, Task<string>>? provider = null,
        CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        if (image.Length is < 1 or > 8388608) throw new ArgumentOutOfRangeException(nameof(image));
        if (provider is null) return (false, null);

        var text = await provider(image, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (text is not { Length: <= 2048 } || string.IsNullOrWhiteSpace(text))
            throw new InvalidOperationException("Expected a nonblank caption of at most 2048 characters.");
        return (true, text);
    }
}
