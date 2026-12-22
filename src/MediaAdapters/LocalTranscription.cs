#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>One transcript for an approved audio clip.</summary>
public static class LocalTranscription
{
    /// <summary>Call the supplied transcriber or return (false, null) when absent.</summary>
    public static async Task<(bool Supported, string? Value)> TranscribeAsync(
        ReadOnlyMemory<byte> audio,
        Func<ReadOnlyMemory<byte>, CancellationToken, Task<string>>? provider = null,
        CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        if (audio.Length is < 1 or > 16777216) throw new ArgumentOutOfRangeException(nameof(audio));
        if (provider is null) return (false, null);

        var text = await provider(audio, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (text is not { Length: <= 32768 } || string.IsNullOrWhiteSpace(text))
            throw new InvalidOperationException("Expected a nonblank transcript of at most 32768 characters.");
        return (true, text);
    }
}
