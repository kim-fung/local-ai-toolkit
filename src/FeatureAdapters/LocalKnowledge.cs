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
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>Retrieve a verbatim citation from passages authorized for this reader.</summary>
public static class LocalKnowledge
{
    /// <summary>Return the first all-term substring match or let a local provider select a zero-based index (query, snapshot, cancellation). Null means no evidence.</summary>
    public static async Task<(int Index, string Quote)?> CiteAsync(string query, string[] passages,
        Func<string, IReadOnlyList<string>, CancellationToken, Task<int?>>? provider = null, CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        ArgumentException.ThrowIfNullOrWhiteSpace(query);
        ArgumentNullException.ThrowIfNull(passages);
        var snapshot = new string[passages.Length];
        for (int i = 0; i < snapshot.Length; i++)
        {
            cancellation.ThrowIfCancellationRequested();
            string passage = passages[i];
            ArgumentException.ThrowIfNullOrWhiteSpace(passage);
            snapshot[i] = passage;
        }
        cancellation.ThrowIfCancellationRequested();
        if (snapshot.Length == 0) return null;
        if (provider is not null)
        {
            var view = Array.AsReadOnly(snapshot);
            cancellation.ThrowIfCancellationRequested();
            int? index = await provider(query, view, cancellation).ConfigureAwait(false);
            cancellation.ThrowIfCancellationRequested();
            if (index is null) return null;
            if (index < 0 || index >= snapshot.Length) throw new InvalidOperationException("Invalid citation index.");
            return (index.Value, snapshot[index.Value]);
        }
        string[] terms = query.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        for (int i = 0; i < snapshot.Length; i++)
        {
            bool matched = Array.TrueForAll(terms, term =>
            {
                cancellation.ThrowIfCancellationRequested();
                return snapshot[i].Contains(term, StringComparison.OrdinalIgnoreCase);
            });
            cancellation.ThrowIfCancellationRequested();
            if (matched) return (i, snapshot[i]);
        }
        return null;
    }
}
