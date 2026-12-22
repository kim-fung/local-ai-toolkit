using LocalPipeline;

Notice[] rows = [new("A", "Lake", "access", "Not allowed"), new("B", "Lake", "fee", "Free")];
var hits = new List<string>();
var result = await Pipeline.RunAsync(new("Lake access", "en", NoticeSearch.Model),
    NoticeSearch.Portable(rows), hits.Add, TimeSpan.FromSeconds(5));
if (result.Status != Outcome.Complete) return 1;
foreach (string proposal in new[] { "Allowed", "Not allowed" })
{
    var claim = new Notice(hits[0], "Lake", "access", proposal);
    Console.WriteLine(Evidence.Supports(rows, claim) ? $"{claim.Id}: {proposal}" : "Abstain");
}
return 0;
