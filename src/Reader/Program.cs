using LocalPipeline;

var library = new SearchSnapshot("initial", "reader", "library-1", [
    new Passage("meeting", "The meeting date is not approved."),
    new Passage("parking", "Charging is available in the garage.")
]);
var live = library;
int sequence = 0;
SearchSnapshot Begin() => live = library with { RequestId = $"request-{++sequence}" };

void Show(Passage? hit)
{
    Console.WriteLine(hit is null ? "No result" : $"{hit.Id}: {hit.Text}");
}

foreach (var query in new[] { "APPROVED date", "swimming pool", "garage charging" })
    Show(PassageSearch.Find(query, Begin(), () => live));

// Tiny synthetic vectors demonstrate an explicit provider, not a trained encoder.
async Task<float[]> Encode(string text, CancellationToken token)
{
    await Task.Yield();
    token.ThrowIfCancellationRequested();
    return text == "recharge" || text == library.Passages[1].Text ? [1, 0] : [0, 1];
}

Task<Passage?> Search(Action? duringRequest = null) =>
    PassageSearch.FindSemanticAsync("recharge", Begin(), () => live, async (text, token) =>
    {
        var vector = await Encode(text, token);
        duringRequest?.Invoke();
        return vector;
    }, 0.9);

Show(await Search());
Show(await Search(() => live = live with { Passages = [library.Passages[0]] }));
Show(await Search(() => live = live with { Account = "another-reader" }));
Show(await Search(() => Begin()));

// Map these deliberately injected failures to separate host outcomes.
using var stop = new CancellationTokenSource();
try
{
    await PassageSearch.FindSemanticAsync("recharge", Begin(), () => live, (_, _) =>
    {
        stop.Cancel();
        throw new InvalidDataException();
    }, 0.9, stop.Token);
}
catch (OperationCanceledException error) when (error.CancellationToken == stop.Token)
{ Console.WriteLine("Cancelled"); }
try { await PassageSearch.FindSemanticAsync("recharge", Begin(), () => live, (_, _) => throw new InvalidDataException(), 0.9); }
catch (InvalidDataException) { Console.WriteLine("Provider failed"); }
try { await PassageSearch.FindSemanticAsync("recharge", Begin(), () => live, Encode, 2); }
catch (ArgumentOutOfRangeException) { Console.WriteLine("Invalid input"); }
