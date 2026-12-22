using LocalPipeline;

var library = new SearchSnapshot("initial", "reader", "library-1", [
    new Passage("meeting", "The meeting date is not approved."),
    new Passage("parking", "Charging is available in the garage.")
]);
var live = library;
int sequence = 0;
SearchSnapshot Begin() => live = library with { RequestId = $"request-{++sequence}" };

void Show(string query, Func<string, double[]>? encode = null)
{
    var request = Begin();
    var hit = PassageSearch.Find(query, request, () => live, encode, encode is null ? null : 0.9);
    Console.WriteLine(hit is null ? "No result" : $"{hit.Id}: {hit.Text}");
}

Show("APPROVED date");
Show("swimming pool");
Show("garage charging");

// Tiny synthetic vectors demonstrate an explicit provider, not a trained encoder.
double[] Encode(string text) => text == "recharge" || text == library.Passages[1].Text ? [1, 0] : [0, 1];
Show("recharge", Encode);
Show("recharge", text =>
{
    live = live with { Passages = [library.Passages[0]] };
    return Encode(text);
});
Show("recharge", text => { live = live with { Account = "another-reader" }; return Encode(text); });
Show("recharge", text => { Begin(); return Encode(text); });

// Map these deliberately injected failures to separate host outcomes.
using var stop = new CancellationTokenSource();
try
{
    PassageSearch.Find("recharge", Begin(), () => live, _ =>
    {
        stop.Cancel();
        throw new InvalidDataException();
    }, 0.9, stop.Token);
}
catch (OperationCanceledException error) when (error.CancellationToken == stop.Token)
{ Console.WriteLine("Cancelled"); }
try { PassageSearch.Find("recharge", Begin(), () => live, _ => throw new InvalidDataException(), 0.9); }
catch (InvalidDataException) { Console.WriteLine("Provider failed"); }
try { PassageSearch.Find("recharge", Begin(), () => live, Encode, 2); }
catch (ArgumentOutOfRangeException) { Console.WriteLine("Invalid input"); }
