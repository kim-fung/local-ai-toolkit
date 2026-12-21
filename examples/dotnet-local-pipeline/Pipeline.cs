record SummaryRequest(string Text, string Language);
enum Destination { Unknown, Local, Cloud }
enum Outcome { Incomplete, Complete, UnavailableBeforeEffects, Denied, PossibleEffect }

interface IProvider
{
    Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token);
}

record Route(Destination Destination, string QualifiedLanguage, Func<IProvider> Open)
{
    public bool Allows(SummaryRequest request) => Destination == Destination.Local
        && !string.IsNullOrWhiteSpace(request.Language) && QualifiedLanguage == request.Language;
}

class Pipeline(Route incumbent, Route? candidate = null) : IProvider
{
    public async Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token)
    {
        token.ThrowIfCancellationRequested();
        var first = candidate ?? incumbent;
        if (!first.Allows(request)) return Outcome.Denied;

        var result = await Attempt(first);
        if (result != Outcome.UnavailableBeforeEffects || candidate is null || !incumbent.Allows(request))
            return result;

        return await Attempt(incumbent); // Never retry the backup.

        async Task<Outcome> Attempt(Route route)
        {
            token.ThrowIfCancellationRequested();
            var provider = route.Open();
            token.ThrowIfCancellationRequested();
            bool published = false;
            bool hasContent = false;
            var status = await provider.SummarizeAsync(request, chunk =>
            {
                token.ThrowIfCancellationRequested();
                published = true; // Commit before handing control to the consumer.
                hasContent |= !string.IsNullOrWhiteSpace(chunk);
                emit(chunk);
            }, token);
            token.ThrowIfCancellationRequested();
            if (status == Outcome.Complete && !hasContent) return Outcome.Incomplete;
            return published && status == Outcome.UnavailableBeforeEffects ? Outcome.Incomplete : status;
        }
    }
}
