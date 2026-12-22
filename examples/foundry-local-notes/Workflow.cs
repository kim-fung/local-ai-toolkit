using System.Text.Json;

interface ILocalModel
{
    bool Staged { get; }
    string? ConfirmedVariant { get; }
    Task<bool> Registered(CancellationToken ct);
    Task Register(CancellationToken ct);
    Task<bool> Cached(CancellationToken ct);
    Task Load(CancellationToken ct);
    INoteSession OpenSession();
    Task Unload(CancellationToken ct);
}

interface INoteSession : IDisposable
{
    ulong Turns { get; }
    // Serial deltas; return only after the terminal response and stream cleanup.
    Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct);
}

record NoteReview(string Decision, string OpenQuestion)
{
    public static NoteReview? Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (document.RootElement.ValueKind != JsonValueKind.Object) return null;
            string? decision = null, open = null;
            foreach (var field in document.RootElement.EnumerateObject())
            {
                if (field.Value.ValueKind != JsonValueKind.String) return null;
                string value = field.Value.GetString()!.Trim();
                if (value.Length is 0 or > 512 || value.Any(char.IsControl)) return null;
                if (field.Name == "decision" && decision is null) decision = value;
                else if (field.Name == "openQuestion" && open is null) open = value;
                else return null;
            }
            return decision != null && open != null ? new(decision, open) : null;
        }
        catch (JsonException) { return null; }
    }
}

record Result(int Code, string Text);

static class Workflow
{
    public const string Variant = "notes-generic-cpu:1";

    const string Garden = "Mira chose tulips for April. The team rejected roses. Delivery date is open.";
    const string Orbit = "Mina postponed the satellite test. June 8 is proposed, not confirmed.";

    public static async Task<Result> Run(string[] args, ILocalModel model, CancellationToken ct,
        ushort cleanupSeconds = 10, bool structuredReview = false)
    {
        bool setup = args is ["--approve-registration"];
        string[] notes = args switch
        {
            [] or ["garden"] => [Garden],
            ["orbit"] => [Orbit],
            ["--both"] => [Garden, Orbit],
            _ => []
        };
        if (!setup && notes.Length == 0) return new(2, "Usage: Notes [garden|orbit|--both|--approve-registration]");

        try
        {
            ct.ThrowIfCancellationRequested();
            if (!model.Staged) return new(3, "Missing local files. Ask the administrator to verify staging.");
            if (model.ConfirmedVariant != Variant) return new(3, "Local prerequisites unconfirmed. Review the offline checklist first.");
            bool registered = await model.Registered(ct);
            ct.ThrowIfCancellationRequested();
            if (!registered)
            {
                if (!setup) return new(3, "Not registered. Review and approve local setup first.");
                if (!model.Staged || model.ConfirmedVariant != Variant) return new(3, "Recheck local prerequisites before registration.");
                ct.ThrowIfCancellationRequested();
                await model.Register(ct);
                ct.ThrowIfCancellationRequested();
                registered = await model.Registered(ct);
                ct.ThrowIfCancellationRequested();
                if (!registered) return new(3, "Registration incomplete. Review before retrying.");
            }
            bool cached = await model.Cached(ct);
            ct.ThrowIfCancellationRequested();
            if (!cached || !model.Staged || model.ConfirmedVariant != Variant) return new(3, "Verify prerequisites, staging, cache and location before retrying.");
            if (setup) return new(0, "Registered locally. Inference not tested.");

            var summaries = new List<string>();
            await model.Load(ct);
            try
            {
                foreach (string note in notes)
                {
                    string? summary = await Summarize(model, note, structuredReview, ct);
                    if (summary is null) break;
                    summaries.Add(summary);
                }
            }
            finally
            {
                // Never race manager disposal against an outstanding native unload.
                using var cleanup = new CancellationTokenSource(TimeSpan.FromSeconds(cleanupSeconds));
                await model.Unload(cleanup.Token);
                cleanup.Token.ThrowIfCancellationRequested();
            }
            ct.ThrowIfCancellationRequested();
            if (summaries.Count != notes.Length) return new(4, "Incomplete summary. Retry explicitly.");
            return new(0, summaries.Count == 1 ? summaries[0] :
                $"garden: {SingleLine(summaries[0])}{Environment.NewLine}orbit: {SingleLine(summaries[1])}");
        }
        catch (Exception) when (ct.IsCancellationRequested) { return new(130, "Cancelled. Recheck before retrying."); }
        catch (Exception) { return new(4, "Local operation failed. Check runtime, CPU provider and staged files."); }
    }

    static string SingleLine(string summary) => summary.ReplaceLineEndings(" ").Replace('\v', ' ');

    static async Task<string?> Summarize(ILocalModel model, string note, bool structuredReview, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        using var session = model.OpenSession();
        if (session.Turns != 0) return null;
        var summary = await Turn(session,
            "Summarize decisions and open questions in one sentence. Preserve names, dates and negations.\nNote: " + note, ct);
        if (!structuredReview || summary is null) return summary;

        // Reuse history only within this note. Never replay the note or start a fallback session.
        var json = await Turn(session,
            "Check the summary against the original note. Return only a JSON object with exactly two nonempty string fields: decision and openQuestion. Preserve names, dates and negations.", ct);
        if (json is null || NoteReview.Parse(json) is not { } review) return null;
        return $"Decision: {review.Decision} Open: {review.OpenQuestion}";
    }

    static async Task<string?> Turn(INoteSession session, string prompt, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        ulong before = session.Turns;
        var draft = new System.Text.StringBuilder();
        bool complete = await session.Generate(prompt,
            delta => { if (!ct.IsCancellationRequested) draft.Append(delta); }, ct);
        ct.ThrowIfCancellationRequested();
        string text = draft.ToString().Trim();
        return complete && session.Turns == before + 1 && text.Length > 0 ? text : null;
    }
}
