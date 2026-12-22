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
