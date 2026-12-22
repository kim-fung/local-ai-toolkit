using LocalPipeline;
using static LocalPipeline.PassageSearch;

static class PassageChecks
{
    public static void Run(Action<bool, string> check)
    {
        var first = new Passage("A", "Lake access is restricted.");
        var second = new Passage("a", "Park access is open.");
        var start = new SearchSnapshot("request", "account", "revision", [first, second]);
        SearchSnapshot? live = start;
        SearchSnapshot? Current() => live;
        double[] Encode(string text) => text == first.Text ? [0, 1] : [1, 0];

        check(Find("ACCESS lake", start, Current) == first, "whole keyword passage");
        check(Find("lake park", start, Current) is null, "terms must match one passage");
        check(Find(" \t", start, Current) is null && Find("lake", start with { Passages = [] }, Current) is null,
            "blank query and empty snapshot");
        live = start with { Passages = [second, first] };
        check(Find("access", start, Current) == first && Find("other", start, Current, Encode, 1) == second,
            "stable order and ordinal IDs across reorder, inclusive threshold");
        check(Find("lake", start, Current, text => text == "lake" ? [1, 0] : [0, 1], .1) is null,
            "below threshold never falls back");
        live = start with { Passages = [first, second with { Text = "Closed" }] };
        check(Find("lake", start, Current) == first, "unrelated edit preserves keyword hit");
        var mutable = new[] { first, second };
        check(Find("lake", start with { Passages = mutable }, () => { mutable[0] = second; return start; }) == first,
            "copy before first callback");

        foreach (SearchSnapshot? stale in new SearchSnapshot?[] { null, start with { RequestId = "Request" },
            start with { Account = "Account" }, start with { Revision = "Revision" }, start with { Passages = [second] },
            start with { Passages = [first with { Text = "Lake access is open." }] },
            start with { Passages = [first, first] }, start with { Passages = [first, null!] } })
        {
            int reads = 0;
            check(Find("lake", start, () => ++reads == 1 ? start : stale) is null, "reject stale or malformed final state");
            reads = 0;
            check(Find("lake", start, () => ++reads == 1 ? stale : start) is null, "reject stale or malformed dispatch state");
        }

        int calls = 0;
        live = null;
        check(Find("lake", start, Current, _ => { calls++; return [1]; }, 0) is null && calls == 0,
            "early revocation stops query encoding");
        live = start;
        check(Find("lake", start, Current, _ =>
        {
            calls++;
            live = start with { Passages = [second] };
            return [1];
        }, 0) is null && calls == 1, "revocation during encoding stops next call");
        live = start;
        check(Find("lake", start, Current, text =>
        {
            if (text == second.Text) live = null;
            return [1];
        }, 0) is null, "recheck after last encoding");

        live = start;
        using var cancel = new CancellationTokenSource();
        try
        {
            Find("lake", start, Current, _ => { cancel.Cancel(); return [1]; }, 0, cancel.Token);
            throw new Exception("ignored search cancellation");
        }
        catch (OperationCanceledException e) when (e.CancellationToken == cancel.Token)
        { check(true, "cancel during encoding"); }
        try
        {
            Find("lake", start, Current, _ => throw new InvalidDataException(), 0);
            throw new Exception("lost encoder error");
        }
        catch (InvalidDataException) { check(true, "encoder exception propagates"); }

        foreach (var mode in new[] { "invalid vector", "provider failure", "state failure" })
        {
            using var stopped = new CancellationTokenSource();
            try
            {
                SearchSnapshot Read()
                {
                    if (mode != "state failure") return start;
                    stopped.Cancel();
                    throw new InvalidDataException();
                }
                Find("lake", start, Read, _ =>
                {
                    stopped.Cancel();
                    if (mode == "provider failure") throw new InvalidDataException();
                    return [0];
                }, 0, stopped.Token);
                throw new Exception("Expected cancellation");
            }
            catch (OperationCanceledException e) when (e.CancellationToken == stopped.Token)
            { check(true, $"cancellation precedes {mode}"); }
        }

        static bool Invalid(Action action)
        {
            try { action(); return false; }
            catch (ArgumentException) { return true; }
        }
        check(Invalid(() => Find("x", start, Current, Encode)) && Invalid(() => Find("x", start, Current, minimum: 0)) &&
            Invalid(() => Find("x", start, Current, Encode, double.NaN)) && Invalid(() => Find("x", start, Current, Encode, 2)),
            "require explicit valid threshold only with encoder");
        string longId = new('x', 257), longText = new('x', 4097);
        check(Invalid(() => Find(longText, start, Current)), "query length bound");
        SearchSnapshot[] malformed = [start with { RequestId = " " }, start with { Account = longId },
            start with { Revision = null! }, start with { Passages = null! }, start with { Passages = [null!] },
            start with { Passages = [first, first] }, start with { Passages = [new(longId, "x")] },
            start with { Passages = [new(" ", "x")] }, start with { Passages = [new("x", longText)] },
            start with { Passages = [new("x", " ")] },
            start with { Passages = Enumerable.Range(0, 257).Select(i => new Passage(i.ToString(), "x")).ToArray() }];
        check(malformed.All(s => Invalid(() => Find("x", s, Current))), "reject malformed initial snapshots");
    }
}
