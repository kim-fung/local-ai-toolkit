record SummaryRequest(string Text, string Language);
enum Destination { Unknown, Local, Cloud }
enum Outcome { Incomplete, Complete, UnavailableBeforeEffects, Denied, PossibleEffect }

interface IProvider
{
    Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token);
}

record Route(Destination Destination, string QualifiedLanguage, Func<IProvider> Open);

class Pipeline(Route incumbent, Route? candidate = null) : IProvider
{
    public Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token)
        => (candidate ?? incumbent).Open().SummarizeAsync(request, emit, token);
}
