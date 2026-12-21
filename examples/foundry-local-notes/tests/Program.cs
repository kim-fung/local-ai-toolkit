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
var interrupted = new Fake(disk) { Interrupt = stop.Cancel };
var result = await Workflow.Run([setup], interrupted, stop.Token);
Check(result.Code == 130 && interrupted.Calls.SequenceEqual(["lookup", "register"]), "interrupted setup is not success");
Check((await Run(new Fake(disk))).Code == 3, "partial registration cannot run");
var repair = new Fake(disk);
Check((await Run(repair, setup)).Code == 0 && repair.Calls.SequenceEqual(["lookup", "register", "lookup", "cache"]), "explicit retry rechecks registration and cache only");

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
    public Action? Interrupt;
    public bool Complete = true;
    public bool Staged => disk.Staged;
    public Task<bool> Registered(CancellationToken ct) { Calls.Add("lookup"); return Task.FromResult(disk.Registered); }
    public Task<bool> Cached(CancellationToken ct) { Calls.Add("cache"); return Task.FromResult(disk.Cached); }
    public Task Register(CancellationToken ct)
    {
        Calls.Add("register");
        Interrupt?.Invoke();
        ct.ThrowIfCancellationRequested();
        disk.Registered = disk.Cached = true;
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
