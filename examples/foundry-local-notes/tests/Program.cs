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
Check((await Run(first, setup)).Code == 3 && first.Calls.Count == 0, "staging and write approval cannot confirm prerequisites");
first.ConfirmedVariant = Workflow.Variant;
Check((await Run(first)).Code == 3 && first.Calls.SequenceEqual(["lookup"]), "no implicit registration");

using var stop = new CancellationTokenSource();
var interrupted = new Fake(disk) { ConfirmedVariant = Workflow.Variant, BeforeWrite = stop.Cancel };
var result = await Workflow.Run([setup], interrupted, stop.Token);
Check(result.Code == 130 && !disk.Registered && interrupted.Calls.SequenceEqual(["lookup", "register"]), "cancel before catalog write leaves no entry");
Check((await Run(new Fake(disk) { ConfirmedVariant = Workflow.Variant })).Code == 3, "restart after early cancellation needs approval");
var repair = new Fake(disk) { ConfirmedVariant = Workflow.Variant };
Check((await Run(repair, setup)).Code == 0 && repair.Calls.SequenceEqual(["lookup", "register", "lookup", "cache"]), "approved retry creates and validates the missing entry");

var persisted = new Assets { Staged = true };
using var late = new CancellationTokenSource();
var writer = new Fake(persisted) { ConfirmedVariant = Workflow.Variant, AfterWrite = late.Cancel };
result = await Workflow.Run([setup], writer, late.Token);
Check(result.Code == 130 && persisted.Registered && writer.Calls.SequenceEqual(["lookup", "register"]),
    "late cancellation suppresses setup success even when the entry persists");

foreach (bool approve in new[] { false, true })
{
    var attempt = new Fake(persisted) { ConfirmedVariant = Workflow.Variant };
    result = approve ? await Run(attempt, setup) : await Run(attempt);
    Check(result.Code == 3 && attempt.Calls.SequenceEqual(["lookup", "cache"]),
        $"{(approve ? "approved retry" : "restart")} rejects unusable entry without another write or inference");
}

persisted.Cached = true; // Simulate external repair, not automatic acquisition.
var stale = new Fake(persisted) { ConfirmedVariant = Workflow.Variant, DuringCacheCheck = () => persisted.Staged = false };
Check((await Run(stale, setup)).Code == 3 && stale.Calls.SequenceEqual(["lookup", "cache"]),
    "a positive cache result cannot mask lost staging during revalidation");
persisted.Staged = true;
var recheck = new Fake(persisted) { ConfirmedVariant = Workflow.Variant };
Check((await Run(recheck, setup)).Code == 0 && recheck.Calls.SequenceEqual(["lookup", "cache"]),
    "approved retry validates the repaired entry without registering again");
string[] lifecycle = ["lookup", "cache", "load", "generate", "unload"];
var recovered = new Fake(persisted) { ConfirmedVariant = Workflow.Variant };
result = await Run(recovered);
Check(result.Code == 0 && result.Text == "draft" && recovered.Calls.SequenceEqual(lifecycle),
    "restart reuses repaired entry only after fresh validation");

var restart = new Fake(disk);
Check((await Run(restart)).Code == 3 && restart.Calls.Count == 0, "cached restart still requires confirmation");
restart.ConfirmedVariant = "notes-generic-cpu:0";
Check((await Run(restart)).Code == 3 && restart.Calls.Count == 0, "confirmation for another variant cannot authorize restart");
restart.ConfirmedVariant = Workflow.Variant;
Check((await Run(restart)).Text == "draft" && restart.Calls.SequenceEqual(lifecycle), "clean cached restart");
disk.Cached = false;
var missing = new Fake(disk) { ConfirmedVariant = Workflow.Variant };
Check((await Run(missing)).Code == 3 && missing.Calls.SequenceEqual(["lookup", "cache"]), "registration alone cannot run");
disk.Cached = true;

using var cancel = new CancellationTokenSource();
var session = new Fake(disk) { ConfirmedVariant = Workflow.Variant, Interrupt = cancel.Cancel };
result = await Workflow.Run(["garden"], session, cancel.Token);
Check(result.Code == 130 && !result.Text.Contains("dra") && session.Calls.SequenceEqual(lifecycle), "unload and drop cancelled draft despite late successful finish");
session.Interrupt = null;
session.Complete = false;
result = await Run(session, "garden");
Check(result.Code != 0 && !result.Text.Contains("draft"), "reject truncated output");
session.Complete = true;
Check((await Run(session, "garden")).Text == "draft" && (await Run(session, "orbit")).Text == "draft", "fresh drafts on retry and note switch");
Check(session.Prompts.Count == 4 && session.Prompts.Take(3).All(p => p.Contains("tulips") && !p.Contains("satellite")) &&
    session.Prompts.Last().Contains("satellite") && !session.Prompts.Last().Contains("tulips"), "isolated prompts");

foreach (string stage in new[] { "lookup", "cache", "load", "unload" })
{
    using var cts = new CancellationTokenSource();
    var attempt = new Fake(disk) { ConfirmedVariant = Workflow.Variant, OnCall = name => { if (name == stage) cts.Cancel(); } };
    result = await Workflow.Run([], attempt, cts.Token);
    string[] expected = stage switch
    {
        "lookup" => ["lookup"],
        "cache" => ["lookup", "cache"],
        "load" => ["lookup", "cache", "load", "unload"],
        _ => lifecycle
    };
    Check(result.Code == 130 && !result.Text.Contains("dra") && attempt.Calls.SequenceEqual(expected), $"cancel at {stage} respects load ownership");
}

foreach (string stage in new[] { "load", "stream", "unload" })
{
    var fault = new Fake(disk) { ConfirmedVariant = Workflow.Variant, OnCall = name => { if (name == stage) throw new Exception("private detail"); } };
    result = await Run(fault);
    Check(result.Code == 4 && !result.Text.Contains("dra") && !result.Text.Contains("private detail") &&
        fault.Calls.SequenceEqual(stage == "load" ? lifecycle[..3] : lifecycle), $"{stage} fault suppresses output and provider details");
}

var blank = new Fake(disk) { ConfirmedVariant = Workflow.Variant, Chunks = [" ", "\n"] };
Check((await Run(blank)).Code == 4 && blank.Calls.SequenceEqual(lifecycle), "successful finish with blank output is incomplete");
var finish = new TaskCompletionSource<bool>();
var pending = new Fake(disk) { ConfirmedVariant = Workflow.Variant, Finish = finish.Task, Chunks = [" one", " ", "two "] };
var summary = Run(pending);
Check(!summary.IsCompleted && pending.Calls.SequenceEqual(lifecycle[..4]), "wait for terminal result before unloading or publishing");
finish.SetResult(true);
Check((await summary) == new Result(0, "one two") && pending.Calls.SequenceEqual(lifecycle), "commit ordered chunks once after cleanup");

const string both = "--both";
string[] pair = ["lookup", "cache", "load", "generate", "generate", "unload"];
Fake Ready() => new(disk) { ConfirmedVariant = Workflow.Variant };
var invalid = Ready();
Check((await Run(invalid, both, setup)).Code == 2 && (await Run(invalid, both, "garden")).Code == 2 &&
    invalid.Calls.Count == 0, "batch cannot mix setup or extra arguments");

var batch = Ready();
var firstFinish = new TaskCompletionSource<bool>();
var released = new TaskCompletionSource();
batch.Finish = firstFinish.Task;
batch.Release = released.Task;
batch.Chunks = [" first "];
var work = Run(batch, both);
Check(!work.IsCompleted && batch.Calls.SequenceEqual(pair[..4]), "second request waits for first terminal result");
batch.Chunks = ["sec", "ond"];
batch.Finish = null;
firstFinish.SetResult(true);
await batch.Unloading.Task.WaitAsync(TimeSpan.FromSeconds(5));
Check(!work.IsCompleted && batch.Calls.SequenceEqual(pair), "one load, sequential requests and no publication during unload");
released.SetResult();
Check(await work == new Result(0, $"garden: first{Environment.NewLine}orbit: second") &&
    batch.Prompts[0] == session.Prompts.First() && batch.Prompts[1] == session.Prompts.Last(),
    "ordered independent prompts and drafts match single-note behavior");

var multiline = Ready();
multiline.Chunks = ["one\r", "\norbit: two\ngarden: three\rfour\u0085five\u2028six\u2029seven\feight\vnine"];
Check(await Run(multiline, "garden") == new Result(0, string.Concat(multiline.Chunks)),
    "single-note output preserves embedded line breaks");
const string flat = "one orbit: two garden: three four five six seven eight nine";
Check(await Run(multiline, both) == new Result(0, $"garden: {flat}{Environment.NewLine}orbit: {flat}"),
    "generated line breaks cannot introduce extra batch labels");

foreach (string failure in new[] { "first incomplete", "first cancel", "second blank", "second incomplete", "second fault", "second cancel", "cleanup fault", "cleanup cancel" })
{
    using var caller = new CancellationTokenSource();
    var attempt = Ready();
    attempt.Chunks = ["private first"];
    attempt.OnCall = stage =>
    {
        if (stage == "stream" && attempt.Prompts.Count == 1)
        {
            attempt.Chunks = failure == "second blank" ? [" "] : ["private second"];
            if (failure == "first incomplete") attempt.Complete = false;
            if (failure == "first cancel") caller.Cancel();
        }
        else if (stage == "stream")
        {
            if (failure == "second incomplete") attempt.Complete = false;
            if (failure == "second fault") throw new Exception("private error");
            if (failure == "second cancel") caller.Cancel();
        }
        else if (stage == "unload")
        {
            if (failure == "cleanup fault") throw new Exception("private error");
            if (failure == "cleanup cancel") caller.Cancel();
        }
    };
    result = await Workflow.Run([both], attempt, caller.Token);
    Check(result.Code == (failure.EndsWith("cancel") ? 130 : 4) && !result.Text.Contains("private") &&
        attempt.Calls.SequenceEqual(failure.StartsWith("first") ? lifecycle : pair) &&
        attempt.CleanupToken.CanBeCanceled && !attempt.CleanupToken.IsCancellationRequested,
        $"{failure}: discard entire batch and attempt independent cleanup once");
}

var expired = Ready();
result = await Workflow.Run([both], expired, default, cleanupSeconds: 0);
Check(result.Code == 4 && !result.Text.Contains("draft") && expired.CleanupToken.IsCancellationRequested &&
    expired.Calls.SequenceEqual(pair), "expired cleanup budget rejects even late unload success");

const string valid = """{"decision":"Chosen","openQuestion":"When?"}""";
var reviews = Ready();
var followUp = new TaskCompletionSource<bool>();
reviews.OnCall = stage =>
{
    if (stage == "stream") reviews.Chunks = reviews.Prompts.Count % 2 == 1 ? [valid[..12], valid[12..]] : ["draft"];
    if (stage == "stream" && reviews.Prompts.Count == 2) reviews.Finish = followUp.Task;
};
var reviewing = Workflow.Run([both], reviews, default, structuredReview: true);
Check(!reviewing.IsCompleted && reviews.Opened == 1 && reviews.Closed == 0 && reviews.Prompts.Count == 2,
    "valid JSON alone cannot release the session before the terminal response");
followUp.SetResult(true);
result = await reviewing;
Check(result == new Result(0, $"garden: Decision: Chosen Open: When?{Environment.NewLine}orbit: Decision: Chosen Open: When?") &&
    reviews.SessionIds.SequenceEqual([1, 1, 2, 2]) && reviews.Closed == 2 &&
    reviews.Prompts[1] == reviews.Prompts[3] && !reviews.Prompts[1].Contains("Mira") &&
    reviews.Calls.SequenceEqual(["lookup", "cache", "load", "generate", "generate", "generate", "generate", "unload"]),
    "reuse a session only for the same note's structured follow-up; release both before unload");

foreach (string bad in new[] { "[]", "{}", valid + " extra", valid.Replace("Chosen", " "),
    valid.Replace("\"Chosen\"", "42"), valid.Replace("Chosen", "bad\\nlabel"),
    valid.Replace("{", "{\"extra\":1,"), valid.Replace("{", "{\"decision\":\"other\",") })
    Check(NoteReview.Parse(bad) is null, "reject malformed or unexpected review fields");

foreach (string fault in new[] { "stale", "missing turn", "invalid JSON", "cancel follow-up", "truncated follow-up", "close fault" })
{
    using var caller = new CancellationTokenSource();
    var attempt = Ready();
    attempt.InitialTurns = fault == "stale" ? 1UL : 0UL;
    attempt.Advance = fault != "missing turn";
    attempt.OnCall = stage =>
    {
        if (stage == "close" && fault == "close fault") throw new Exception("private");
        if (stage != "stream") return;
        attempt.Chunks = [fault == "invalid JSON" ? "private" : valid];
        if (attempt.Prompts.Count == 2 && fault == "cancel follow-up") caller.Cancel();
        if (attempt.Prompts.Count == 2 && fault == "truncated follow-up") attempt.Complete = false;
    };
    result = await Workflow.Run([both], attempt, caller.Token, structuredReview: true);
    Check(result.Code == (caller.IsCancellationRequested ? 130 : 4) && !result.Text.Contains("Chosen") &&
        !result.Text.Contains("private") && !result.Text.Contains("draft") && attempt.Closed == 1 &&
        attempt.Prompts.Count == (fault == "stale" ? 0 : fault == "missing turn" ? 1 : 2) && attempt.Calls.Last() == "unload",
        $"{fault}: suppress both notes, dispose and unload without retry");
}

sealed class Assets { public bool Staged, Registered, Cached; }

sealed class Fake(Assets disk) : ILocalModel
{
    public List<string> Calls = [], Prompts = [];
    public Action? BeforeWrite, AfterWrite, DuringCacheCheck, Interrupt;
    public Action<string>? OnCall;
    public string[] Chunks = ["dra", "ft"];
    public Task<bool>? Finish;
    public string? ConfirmedVariant { get; set; }
    public bool Complete = true;
    public bool Staged => disk.Staged;
    void Record(string name) { Calls.Add(name); OnCall?.Invoke(name); }
    public Task<bool> Registered(CancellationToken ct) { Record("lookup"); return Task.FromResult(disk.Registered); }
    public Task<bool> Cached(CancellationToken ct)
    {
        Record("cache");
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
    public Task Load(CancellationToken ct) { Record("load"); return Task.CompletedTask; }
    public CancellationToken CleanupToken;
    public TaskCompletionSource Unloading = new();
    public Task Release = Task.CompletedTask;
    public Task Unload(CancellationToken ct)
    {
        if (Opened != Closed) throw new Exception("Session still open");
        CleanupToken = ct;
        Record("unload");
        Unloading.TrySetResult();
        return Release;
    }
    public List<int> SessionIds = [];
    public int Opened, Closed;
    public ulong InitialTurns;
    public bool Advance = true;
    public INoteSession OpenSession() => new Session(this, ++Opened);
    sealed class Session(Fake owner, int id) : INoteSession
    {
        public ulong Turns { get; private set; } = owner.InitialTurns;
        public async Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct)
        {
            owner.SessionIds.Add(id);
            bool complete = await owner.Generate(prompt, append, ct);
            if (complete && owner.Advance) Turns++;
            return complete;
        }
        public void Dispose() { owner.Closed++; owner.OnCall?.Invoke("close"); }
    }
    Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct)
    {
        Calls.Add("generate");
        Prompts.Add(prompt);
        var chunks = Chunks;
        for (int i = 0; i < chunks.Length; i++)
        {
            append(chunks[i]);
            if (i == 0) { OnCall?.Invoke("stream"); Interrupt?.Invoke(); }
        }
        return Finish ?? Task.FromResult(Complete);
    }
}
