using LocalPipeline;

int count = 0;
void Check(bool ok, string name)
{
    if (!ok) throw new InvalidOperationException(name);
    Console.WriteLine($"ok {++count} - {name}");
}

var row = new Notice("A", "Lake", "access", "Not allowed");
var local = NoticeSearch.Portable([row]);
var request = new Request("Lake", "en", NoticeSearch.Model);
var budget = TimeSpan.FromSeconds(5);
var events = new List<string>();
Route ProbeRoute(string name, Outcome outcome, string? chunk = null, Action? before = null) =>
    local with { Runtime = name, Open = _ => new Probe(events, name, outcome, chunk, before) };
var lost = ProbeRoute("first", Outcome.UnavailableBeforeEffects);
var backup = ProbeRoute("second", Outcome.Complete, "A");

async Task Expect(string name, Route primary, Outcome status, string trace, Route? alternate = null,
    bool retried = false)
{
    events.Clear();
    var result = await Pipeline.RunAsync(request, primary, events.Add, budget, fallback: alternate);
    Check(result.Status == status && string.Join('|', events) == trace &&
        result.UsedFallback == retried && result.Model == request.Expected &&
        result.Runtime == (retried ? alternate!.Runtime : primary.Runtime), name);
}

await Expect("no implicit retry", lost, Outcome.UnavailableBeforeEffects, "+first|-first");
await Expect("release before explicit retry", lost, Outcome.Complete, "+first|-first|+second|A|-second", backup, retried: true);
await Expect("backup also pinned", lost, Outcome.IntegrityFailure, "+first|-first", backup with { Artifact = [1] }, retried: true);
await Expect("unknown primary", lost with { Location = Location.Unknown }, Outcome.Denied, "", backup);
await Expect("remote backup", lost, Outcome.UnavailableBeforeEffects, "+first|-first", backup with { Location = Location.Remote });
await Expect("wrong language", lost with { Language = "fr" }, Outcome.Denied, "", backup);
await Expect("wrong revision", lost with { Model = local.Model with { Revision = "2" } }, Outcome.Denied, "", backup);
await Expect("bad bytes", lost with { Artifact = [1, 3] }, Outcome.IntegrityFailure, "", backup);
var mutable = (byte[])local.Artifact.Clone();
await Expect("open verified snapshot", lost with { Artifact = mutable, Open = bytes =>
{
    mutable[0] = 0;
    if (bytes.Span[0] != 3) throw new InvalidDataException();
    return local.Open(bytes);
} }, Outcome.Complete, "A");
await Expect("empty emission commits", ProbeRoute("first", Outcome.UnavailableBeforeEffects, ""), Outcome.Incomplete, "+first||-first", backup);
await Expect("partial stream", ProbeRoute("first", Outcome.UnavailableBeforeEffects, "a"), Outcome.Incomplete, "+first|a|-first", backup);
await Expect("blank success", ProbeRoute("first", Outcome.Complete, " "), Outcome.Incomplete, "+first| |-first", backup);
await Expect("side effect", ProbeRoute("first", Outcome.PossibleEffect), Outcome.PossibleEffect, "+first|-first", backup);
await Expect("refusal", ProbeRoute("first", Outcome.Denied), Outcome.Denied, "+first|-first", backup);
await Expect("no lexical hit", NoticeSearch.Portable([]), Outcome.Incomplete, "", backup);

using var caller = new CancellationTokenSource();
events.Clear();
try
{
    var late = ProbeRoute("first", Outcome.UnavailableBeforeEffects, "late", caller.Cancel);
    await Pipeline.RunAsync(request, late, events.Add, budget, caller.Token, backup);
    throw new Exception("ignored cancellation");
}
catch (OperationCanceledException e) when (e.CancellationToken == caller.Token)
{
    Check(string.Join('|', events) == "+first|-first", "reject late emission and release");
}
events.Clear();
try
{
    await Pipeline.RunAsync(request, lost, events.Add, budget, caller.Token, backup);
    throw new Exception("ignored prior cancellation");
}
catch (OperationCanceledException) { Check(events.Count == 0, "cancel before open"); }
try
{
    var wait = ProbeRoute("wait", Outcome.UnavailableBeforeEffects);
    await Pipeline.RunAsync(request, wait, events.Add, TimeSpan.FromMilliseconds(100), fallback: backup);
    throw new Exception("ignored deadline");
}
catch (TimeoutException) { Check(string.Join('|', events) == "+wait|-wait", "timeout releases without retry"); }
events.Clear();
try
{
    await Pipeline.RunAsync(request, backup, _ => throw new InvalidDataException(), budget, fallback: lost);
    throw new Exception("lost callback error");
}
catch (InvalidDataException) { Check(string.Join('|', events) == "+second|-second", "release on callback failure"); }

Check(Evidence.Supports([row], row), "exact support");
Check(!Evidence.Supports([row], row with { Value = "Allowed" }), "negation");
Check(!Evidence.Supports([row], row with { Id = "B" }), "wrong citation");
Check(!Evidence.Supports([row, row], row), "duplicate citation");
Check(!Evidence.Supports([row, row with { Id = "B", Value = "Allowed" }], row), "conflicting notice");
Check(!Evidence.Supports([], row), "no stale evidence");
PassageChecks.Run(Check);
await CaptionChecks.Run(Check);
Console.WriteLine($"1..{count}");

sealed class Probe(List<string> events, string name, Outcome outcome, string? chunk, Action? before) : ISession
{
    public async Task<Outcome> StreamAsync(string query, Action<string> emit, CancellationToken token)
    {
        events.Add("+" + name);
        if (name == "wait") await Task.Delay(5000, token);
        before?.Invoke();
        if (chunk != null) emit(chunk);
        return outcome;
    }
    public void Dispose() => events.Add("-" + name);
}
