using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

sealed record Passage(string Title, string Text);
sealed record Topic(string Question, string Keyword);

interface ISearch
{
    Task<Passage?> FindAsync(Topic topic, bool semantic, CancellationToken token);
}

sealed class Guide : ISearch
{
    public static readonly Topic[] Topics = [
        new("Where can I recharge my electric car?", "charging"),
        new("How do I get paid back for a work trip?", "reimbursement"),
        new("How can I book a meeting space?", "conference"),
        new("Where is the swimming pool?", "swimming")
    ];
    static readonly Passage[] Notes = [
        new("Travel expenses", "Submit itemized receipts for business travel reimbursement within thirty days."),
        new("Parking garage", "Electric vehicle charging stations are on the lower level of the parking garage."),
        new("Room reservations", "Reserve a conference room by adding its calendar to your meeting invitation.")
    ];

    public async Task<Passage?> FindAsync(Topic topic, bool semantic, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        if (!semantic) return Notes.FirstOrDefault(n => n.Text.Contains(topic.Keyword, StringComparison.OrdinalIgnoreCase));
        var ranked = await Semantic.Rank(Notes, topic.Question, token).ConfigureAwait(false);
        return ranked.FirstOrDefault();
    }
}

// Own on the UI thread. Invalidate before cancellation, even for providers that ignore the token.
sealed class Lookup(ISearch service, Action<string, Passage?, bool> render)
{
    CancellationTokenSource? active;

    public void Stop()
    {
        var old = active;
        active = null;
        old?.Cancel();
    }

    public async Task Start(Topic topic, bool semantic)
    {
        Stop();
        using var request = active = new CancellationTokenSource();
        render(semantic ? "Checking cached files and ranking with MiniLM…" : "Looking up the keyword…", null, true);
        Passage? result = null;
        string status;
        try
        {
            result = await service.FindAsync(topic, semantic, request.Token);
            var method = semantic ? "MiniLM" : $"Keyword: {topic.Keyword}";
            status = result is null ? $"{method} found no match. Try another question." : method;
        }
        catch (OperationCanceledException) { status = "Search timed out. Retry or use keywords."; }
        catch (Exception) { status = "Search unavailable. Check the cached files or retry without MiniLM."; }
        if (active != request) return;
        active = null;
        render(status, result, false);
    }
}
