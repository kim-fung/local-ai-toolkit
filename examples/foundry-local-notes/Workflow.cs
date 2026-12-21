interface ILocalModel
{
    bool Staged { get; }
    Task<bool> Registered(CancellationToken ct);
    Task Register(CancellationToken ct);
    Task<bool> Cached(CancellationToken ct);
    Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct);
}

record Result(int Code, string Text);

static class Workflow
{
    public static async Task<Result> Run(string[] args, ILocalModel model, CancellationToken ct)
    {
        bool setup = args is ["--approve-registration"];
        string? note = args switch
        {
            [] or ["garden"] => "Mira chose tulips for April. The team rejected roses. Delivery date is open.",
            ["orbit"] => "Mina postponed the satellite test. June 8 is proposed, not confirmed.",
            _ => null
        };
        if (!setup && note is null) return new(2, "Usage: Notes [garden|orbit|--approve-registration]");

        try
        {
            ct.ThrowIfCancellationRequested();
            if (!model.Staged) return new(3, "Missing local files. Ask the administrator to verify staging.");
            if (!await model.Registered(ct))
            {
                if (!setup) return new(3, "Not registered. Review and approve local setup first.");
                ct.ThrowIfCancellationRequested();
                await model.Register(ct);
                ct.ThrowIfCancellationRequested();
                if (!await model.Registered(ct)) return new(3, "Registration incomplete. Review before retrying.");
            }
            bool cached = await model.Cached(ct);
            ct.ThrowIfCancellationRequested();
            if (!cached || !model.Staged) return new(3, "Registration exists but assets are unavailable. Verify staging, cache and location before retrying.");
            if (setup) return new(0, "Registered locally. Inference not tested.");

            var draft = new System.Text.StringBuilder();
            bool complete = await model.Generate(
                "Summarize decisions and open questions in one sentence. Preserve names, dates and negations.\nNote: " + note,
                delta => { if (!ct.IsCancellationRequested) draft.Append(delta); }, ct);
            ct.ThrowIfCancellationRequested();
            string text = draft.ToString().Trim();
            return complete && text.Length > 0 ? new(0, text) : new(4, "Incomplete summary. Retry explicitly.");
        }
        catch (Exception) when (ct.IsCancellationRequested) { return new(130, "Cancelled. Recheck before retrying."); }
        catch (Exception) { return new(4, "Local operation failed. Check runtime, CPU provider and staged files."); }
    }
}
