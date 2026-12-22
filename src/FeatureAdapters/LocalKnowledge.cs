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
        var snapshot = (string[])passages.Clone();
        foreach (string passage in snapshot) ArgumentException.ThrowIfNullOrWhiteSpace(passage);
        if (snapshot.Length == 0) return null;
        if (provider is not null)
        {
            int? index = await provider(query, Array.AsReadOnly(snapshot), cancellation).ConfigureAwait(false);
            cancellation.ThrowIfCancellationRequested();
            if (index is null) return null;
            if (index < 0 || index >= snapshot.Length) throw new InvalidOperationException("Invalid citation index.");
            return (index.Value, snapshot[index.Value]);
        }
        string[] terms = query.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
        for (int i = 0; i < snapshot.Length; i++)
        {
            cancellation.ThrowIfCancellationRequested();
            if (Array.TrueForAll(terms, term => snapshot[i].Contains(term, StringComparison.OrdinalIgnoreCase)))
                return (i, snapshot[i]);
        }
        return null;
    }
}
