/*
MIT License

Copyright (c) 2026 Windows Local AI contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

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
