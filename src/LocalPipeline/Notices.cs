namespace LocalPipeline;

public sealed record Notice(string Id, string Subject, string Field, string Value);

public static class Evidence
{
    // A retrieval hit is a candidate, not proof. Check the entire current snapshot.
    public static bool Supports(IEnumerable<Notice> current, Notice claim)
    {
        var ids = new HashSet<string>();
        bool cited = false;
        foreach (var row in current)
        {
            if (string.IsNullOrWhiteSpace(row.Id) || !ids.Add(row.Id) ||
                string.IsNullOrWhiteSpace(row.Subject) || string.IsNullOrWhiteSpace(row.Field) ||
                string.IsNullOrWhiteSpace(row.Value)) return false;
            if (row.Subject != claim.Subject || row.Field != claim.Field) continue;
            if (row.Value != claim.Value) return false;
            cited |= row.Id == claim.Id;
        }
        return cited;
    }
}

// Tiny two-feature lexical model: subject and field term weights, respectively.
public static class NoticeSearch
{
    public static ModelId Model { get; } = new("notice-weights", "1",
        "67294D0EFF78C6DBF4AE91576D495F81CA8F9967119CFF318132F79D41285DFC");

    public static Route Portable(IEnumerable<Notice> current)
    {
        var rows = current.ToArray();
        return new("managed-lexical", Location.Local, "en", Model, [3, 1],
            bytes => new SearchSession(rows, bytes));
    }

    sealed class SearchSession(Notice[] rows, ReadOnlyMemory<byte> weights) : ISession
    {
        bool disposed;
        public void Dispose() => disposed = true;

        public Task<Outcome> StreamAsync(string query, Action<string> emit, CancellationToken token)
        {
            if (disposed) throw new ObjectDisposedException(nameof(SearchSession));
            var terms = query.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                .ToHashSet(StringComparer.OrdinalIgnoreCase);
            int Matches(string text) => text.Split(' ').Count(terms.Contains);
            int Score(Notice row)
            {
                token.ThrowIfCancellationRequested();
                return weights.Span[0] * Matches(row.Subject) + weights.Span[1] * Matches(row.Field);
            }
            var hits = rows.Select(row => (row.Id, Score: Score(row))).Where(hit => hit.Score > 0)
                .OrderByDescending(hit => hit.Score).ThenBy(hit => hit.Id, StringComparer.Ordinal);
            foreach (var hit in hits)
            {
                token.ThrowIfCancellationRequested();
                emit(hit.Id);
            }
            return Task.FromResult(Outcome.Complete);
        }
    }
}
