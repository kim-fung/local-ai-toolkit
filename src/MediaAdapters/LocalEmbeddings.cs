#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>One text vector checked against the host's expected dimension.</summary>
public static class LocalEmbeddings
{
    /// <summary>Return a copy of the provider vector or (false, null) when absent.</summary>
    public static async Task<(bool Supported, float[]? Value)> EmbedAsync(
        string text, int dimensions,
        Func<string, CancellationToken, Task<float[]>>? provider = null,
        CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        if (text is not { Length: <= 8192 } || string.IsNullOrWhiteSpace(text))
            throw new ArgumentException("Expected nonblank text of at most 8192 characters.", nameof(text));
        if (dimensions is < 1 or > 8192) throw new ArgumentOutOfRangeException(nameof(dimensions));
        if (provider is null) return (false, null);

        var vector = await provider(text, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (vector?.Length != dimensions) throw new InvalidOperationException("Unexpected vector length.");
        var copy = (float[])vector.Clone();
        foreach (var component in copy)
            if (!float.IsFinite(component)) throw new InvalidOperationException("Expected finite components.");
        cancellation.ThrowIfCancellationRequested();
        return (true, copy);
    }
}
