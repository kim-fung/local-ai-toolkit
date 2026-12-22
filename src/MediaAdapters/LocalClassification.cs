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

/// <summary>One label and normalized score for an approved encoded image.</summary>
public static class LocalClassification
{
    /// <summary>A nonblank label and a finite score between zero and one inclusive.</summary>
    public sealed record Prediction(string Label, double Score);

    /// <summary>Call the supplied classifier or return (false, null) when absent.</summary>
    public static async Task<(bool Supported, Prediction? Value)> ClassifyAsync(
        ReadOnlyMemory<byte> image,
        Func<ReadOnlyMemory<byte>, CancellationToken, Task<Prediction>>? provider = null,
        CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        if (image.Length is < 1 or > 8388608) throw new ArgumentOutOfRangeException(nameof(image));
        if (provider is null) return (false, null);

        var prediction = await provider(image, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (prediction?.Label is not { Length: <= 128 } || string.IsNullOrWhiteSpace(prediction.Label)
            || !double.IsFinite(prediction.Score) || prediction.Score is < 0 or > 1)
            throw new InvalidOperationException("Expected a label and score in [0, 1].");
        return (true, prediction);
    }
}
