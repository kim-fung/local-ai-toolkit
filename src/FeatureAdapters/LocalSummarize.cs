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
