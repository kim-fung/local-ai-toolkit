using WinAi.Integration;

namespace LocalPipeline;

public sealed record Passage(string Id, string Text);
public sealed record SearchSnapshot(string RequestId, string Account, string Revision, IReadOnlyList<Passage> Passages);

public static class PassageSearch
{
    public static Passage? Find(string query, SearchSnapshot snapshot, Func<SearchSnapshot?> current,
        Func<string, double[]>? encode = null, double? minimum = null, CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        ArgumentNullException.ThrowIfNull(query);
        ArgumentNullException.ThrowIfNull(current);
        if (query.Length > 4096) throw new ArgumentOutOfRangeException(nameof(query));
        if (encode is null && minimum.HasValue) throw new ArgumentException("A threshold requires an encoder.");
        if (encode is not null && (minimum is not double floor || !double.IsFinite(floor) || floor is < -1 or > 1))
            throw new ArgumentOutOfRangeException(nameof(minimum));

        var original = Copy(snapshot) ?? throw new ArgumentException("Invalid search snapshot.", nameof(snapshot));
        if (original.Length == 0 || string.IsNullOrWhiteSpace(query)) return null;

        Passage[]? Live()
        {
            cancellation.ThrowIfCancellationRequested();
            SearchSnapshot? state;
            try { state = current(); }
            catch (Exception) when (cancellation.IsCancellationRequested)
            {
                throw new OperationCanceledException(cancellation);
            }
            var rows = state is not null && state.RequestId == snapshot.RequestId &&
                state.Account == snapshot.Account && state.Revision == snapshot.Revision ? Copy(state) : null;
            cancellation.ThrowIfCancellationRequested();
            return rows;
        }

        double[] GuardedEncode(string text)
        {
            // The adapter may encode every candidate. Never send it a revoked snapshot.
            var rows = Live();
            if (rows is null || !new HashSet<Passage>(rows).IsSupersetOf(original)) throw new RevokedException();
            cancellation.ThrowIfCancellationRequested();
            var vector = encode!(text);
            cancellation.ThrowIfCancellationRequested();
            return vector ?? throw new ArgumentException("Missing vector.");
        }

        var before = Live();
        if (before is null || before.Length == 0) return null;
        if (encode is not null && !new HashSet<Passage>(before).IsSupersetOf(original)) return null;
        int? index;
        try
        {
            index = LocalSearch.Find(query, Array.ConvertAll(original, p => p.Text),
                encode is null ? null : GuardedEncode, minimum, cancellation);
        }
        catch (RevokedException) { return null; }
        catch (Exception) when (cancellation.IsCancellationRequested)
        {
            throw new OperationCanceledException(cancellation);
        }

        cancellation.ThrowIfCancellationRequested();
        if (index is null) return null;
        var hit = original[index.Value];
        return before.Contains(hit) && Live()?.Contains(hit) == true ? hit : null;
    }

    private sealed class RevokedException : Exception { }

    private static Passage[]? Copy(SearchSnapshot? state)
    {
        static bool Valid(string? value, int limit = 256) =>
            !string.IsNullOrWhiteSpace(value) && value.Length <= limit;

        if (state is null || !Valid(state.RequestId) || !Valid(state.Account) || !Valid(state.Revision) ||
            state.Passages is not { } rows) return null;
        int count = rows.Count;
        if (count is < 0 or > 256) return null;
        var copy = new Passage[count];
        var ids = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < copy.Length; i++)
        {
            var row = rows[i];
            if (row is null || !Valid(row.Id) || !Valid(row.Text, 4096) || !ids.Add(row.Id)) return null;
            copy[i] = row;
        }
        return copy;
    }
}
