if (args is ["--test"]) return await Checks.RunAsync();
if (args.Length != 0 && args is not ["--rollback"])
{
    Console.Error.WriteLine("Use no arguments, --rollback or --test.");
    return 2;
}

var incumbent = new Route(Destination.Local, "en", () => new ScriptedSummary());
var trial = new Route(Destination.Local, "en", () => new BusyProvider());
IProvider summaries = new Pipeline(incumbent, args.Length == 0 ? trial : null);
var request = new SummaryRequest("Meet at noon. Bring tea.", "en");
var result = await summaries.SummarizeAsync(request, Console.Write, CancellationToken.None);
Console.WriteLine($" [{result}]");
return result == Outcome.Complete ? 0 : 1;

sealed class BusyProvider : IProvider
{
    public Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        Console.WriteLine("Synthetic trial: busy before work started.");
        return Task.FromResult(Outcome.UnavailableBeforeEffects);
    }
}

sealed class ScriptedSummary : IProvider
{
    public async Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token)
    {
        Console.WriteLine("Synthetic incumbent:");
        foreach (var chunk in new[] { "Noon meeting", "; bring tea." })
        {
            await Task.Yield();
            token.ThrowIfCancellationRequested();
            emit(chunk);
        }
        return Outcome.Complete;
    }
}
