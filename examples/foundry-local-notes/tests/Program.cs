static void Check(bool ok, string name)
{
    if (!ok) throw new Exception("FAIL: " + name);
    Console.WriteLine("PASS: " + name);
}

var disk = new Assets();
var first = new Fake(disk);
Task<Result> Run(Fake model, params string[] args) => Workflow.Run(args, model, default);
const string setup = "--approve-registration";
Check((await Run(first, setup, "extra")).Code == 2 && first.Calls.Count == 0, "reject extra input before SDK access");
Check((await Run(first)).Code == 3 && first.Calls.Count == 0, "empty profile needs staged assets");
disk.Staged = true;
Check((await Run(first)).Code == 3 && first.Calls.SequenceEqual(["lookup"]), "no implicit registration");

using var stop = new CancellationTokenSource();
var interrupted = new Fake(disk) { BeforeWrite = stop.Cancel };
var result = await Workflow.Run([setup], interrupted, stop.Token);
Check(result.Code == 130 && !disk.Registered && interrupted.Calls.SequenceEqual(["lookup", "register"]), "cancel before catalog write leaves no entry");
Check((await Run(new Fake(disk))).Code == 3, "restart after early cancellation needs approval");
var repair = new Fake(disk);
Check((await Run(repair, setup)).Code == 0 && repair.Calls.SequenceEqual(["lookup", "register", "lookup", "cache"]), "approved retry creates and validates the missing entry");

var persisted = new Assets { Staged = true };
using var late = new CancellationTokenSource();
var writer = new Fake(persisted) { AfterWrite = late.Cancel };
result = await Workflow.Run([setup], writer, late.Token);
Check(result.Code == 130 && persisted.Registered && writer.Calls.SequenceEqual(["lookup", "register"]),
    "late cancellation suppresses setup success even when the entry persists");

foreach (bool approve in new[] { false, true })
{
    var attempt = new Fake(persisted);
    result = approve ? await Run(attempt, setup) : await Run(attempt);
    Check(result.Code == 3 && attempt.Calls.SequenceEqual(["lookup", "cache"]),
        $"{(approve ? "approved retry" : "restart")} rejects unusable entry without another write or inference");
}

persisted.Cached = true; // Simulate external repair, not automatic acquisition.
var stale = new Fake(persisted) { DuringCacheCheck = () => persisted.Staged = false };
Check((await Run(stale, setup)).Code == 3 && stale.Calls.SequenceEqual(["lookup", "cache"]),
    "a positive cache result cannot mask lost staging during revalidation");
persisted.Staged = true;
var recheck = new Fake(persisted);
Check((await Run(recheck, setup)).Code == 0 && recheck.Calls.SequenceEqual(["lookup", "cache"]),
    "approved retry validates the repaired entry without registering again");
var recovered = new Fake(persisted);
result = await Run(recovered);
Check(result.Code == 0 && result.Text == "draft" && recovered.Calls.SequenceEqual(["lookup", "cache", "generate"]),
    "restart reuses repaired entry only after fresh validation");

var restart = new Fake(disk);
Check((await Run(restart)).Text == "draft" && restart.Calls.SequenceEqual(["lookup", "cache", "generate"]), "clean cached restart");
disk.Cached = false;
var missing = new Fake(disk);
Check((await Run(missing)).Code == 3 && !missing.Calls.Contains("generate"), "registration alone cannot run");
disk.Cached = true;

using var cancel = new CancellationTokenSource();
var session = new Fake(disk) { Interrupt = cancel.Cancel };
result = await Workflow.Run(["garden"], session, cancel.Token);
Check(result.Code == 130 && !result.Text.Contains("draft"), "drop cancelled draft despite late successful finish");
session.Interrupt = null;
session.Complete = false;
result = await Run(session, "garden");
Check(result.Code != 0 && !result.Text.Contains("draft"), "reject truncated output");
session.Complete = true;
Check((await Run(session, "garden")).Text == "draft" && (await Run(session, "orbit")).Text == "draft", "fresh drafts on retry and note switch");
Check(session.Prompts.Count == 4 && session.Prompts.Take(3).All(p => p.Contains("tulips") && !p.Contains("satellite")) &&
    session.Prompts.Last().Contains("satellite") && !session.Prompts.Last().Contains("tulips"), "isolated prompts");

sealed class Assets { public bool Staged, Registered, Cached; }

sealed class Fake(Assets disk) : ILocalModel
{
    public List<string> Calls = [], Prompts = [];
    public Action? BeforeWrite, AfterWrite, DuringCacheCheck, Interrupt;
    public bool Complete = true;
    public bool Staged => disk.Staged;
    public Task<bool> Registered(CancellationToken ct) { Calls.Add("lookup"); return Task.FromResult(disk.Registered); }
    public Task<bool> Cached(CancellationToken ct)
    {
        Calls.Add("cache");
        DuringCacheCheck?.Invoke();
        return Task.FromResult(disk.Cached);
    }
    public Task Register(CancellationToken ct)
    {
        Calls.Add("register");
        BeforeWrite?.Invoke();
        ct.ThrowIfCancellationRequested();
        disk.Registered = true;
        AfterWrite?.Invoke();
        if (!ct.IsCancellationRequested) disk.Cached = true;
        return Task.CompletedTask;
    }
    public Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct)
    {
        Calls.Add("generate");
        Prompts.Add(prompt);
        append("dra");
        Interrupt?.Invoke();
        append("ft");
        return Task.FromResult(Complete);
    }
}
