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
using System.Collections.Generic;
using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>Line-limited summary of approved text.</summary>
public static class LocalSummarize
{
    /// <summary>Take leading nonblank lines or validate a local provider's summary (source, maxLines, cancellation). Trim lines and join with LF.</summary>
    public static async Task<string> SummarizeAsync(string source, int maxLines = 3,
        Func<string, int, CancellationToken, Task<string>>? provider = null, CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        ArgumentException.ThrowIfNullOrWhiteSpace(source);
        if (maxLines < 1) throw new ArgumentOutOfRangeException(nameof(maxLines));
        string text = provider is null ? source : await provider(source, maxLines, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (string.IsNullOrWhiteSpace(text)) throw new InvalidOperationException("Expected a nonblank summary.");
        using var reader = new StringReader(text);
        var lines = new List<string>();
        while (reader.ReadLine() is string line)
        {
            cancellation.ThrowIfCancellationRequested();
            if (string.IsNullOrWhiteSpace(line)) continue;
            if (lines.Count == maxLines) throw new InvalidOperationException("Summary exceeds maxLines.");
            lines.Add(line.Trim());
            if (provider is null && lines.Count == maxLines) break;
        }
        return string.Join("\n", lines);
    }
}
