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
using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>Extract one reviewable, verbatim field value without converting types.</summary>
public static class LocalExtraction
{
    /// <summary>Read a unique case-sensitive 'field: value' line or use a local provider (source, field, cancellation). Null means missing or ambiguous.</summary>
    public static async Task<string?> ExtractAsync(string source, string field,
        Func<string, string, CancellationToken, Task<string?>>? provider = null, CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        ArgumentException.ThrowIfNullOrWhiteSpace(source);
        ArgumentException.ThrowIfNullOrWhiteSpace(field);
        if (field != field.Trim() || field.Contains(':') || field.Contains('\r') || field.Contains('\n'))
            throw new ArgumentException("Expected a trimmed single-line label without colon.", nameof(field));
        if (provider is not null)
        {
            string? value = await provider(source, field, cancellation).ConfigureAwait(false);
            cancellation.ThrowIfCancellationRequested();
            if (value is null) return null;
            if (string.IsNullOrWhiteSpace(value) || !source.Contains(value, StringComparison.Ordinal))
                throw new InvalidOperationException("Expected a nonblank verbatim value.");
            return value;
        }
        using var reader = new StringReader(source);
        string? result = null;
        while (reader.ReadLine() is string line)
        {
            cancellation.ThrowIfCancellationRequested();
            int colon = line.IndexOf(':');
            if (colon < 0 || line[..colon].Trim() != field) continue;
            if (result is not null) return null;
            result = line[(colon + 1)..].Trim();
        }
        return string.IsNullOrEmpty(result) ? null : result;
    }
}
