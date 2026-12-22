using LocalPipeline;

Notice[] rows = [new("B", "Park", "fee", "Free"), new("A", "Lake", "fee", "2 EUR"),
    new("C", "Lake", "access", "Allowed")];
var hits = new List<string>();
var result = await Pipeline.RunAsync(new("Lake fee", "en", NoticeSearch.Model),
    NoticeSearch.Portable(rows), hits.Add, TimeSpan.FromSeconds(5));
if (result.Status != Outcome.Complete) return 1;
Console.WriteLine($"{result.Runtime}: {string.Join(',', hits)}");
return 0;
