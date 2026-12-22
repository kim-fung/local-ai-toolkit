using LocalPipeline;

static class CaptionChecks
{
    public static async Task Run(Action<bool, string> check)
    {
        var request = new CaptionRequest("one", "staff", "image", "v1");
        var start = new CaptionState(request, true, "Saved");
        CaptionState? live = start;
        var complete = new CaptionResult(CaptionStatus.Complete, "A clock");
        int calls = 0;
        Task<CaptionPreview?> Try(CaptionResult reply, Action? during = null) =>
            CaptionReview.SuggestAsync(request, () => live, (target, _) =>
            {
                if (target != request) throw new InvalidDataException();
                calls++;
                during?.Invoke();
                return Task.FromResult(reply);
            });

        live = start with { Allowed = false };
        check(await Try(complete) == null && calls == 0, "no caption dispatch without permission");
        check(await CaptionReview.SuggestAsync(request, () => throw new InvalidDataException(),
            (_, _) => { calls++; return Task.FromResult(complete); }) == null && calls == 0, "state failure blocks dispatch");
        live = start;
        var hit = await Try(complete);
        check(hit is { Text: "A clock", IsManual: false } && CaptionReview.CanDisplay(hit, live), "review a suggestion");
        foreach (var changed in new CaptionState?[] { null, start with { Allowed = false },
            start with { Request = request with { RequestId = "two" } },
            start with { Request = request with { Account = "other" } },
            start with { Request = request with { PhotoId = "another" } },
            start with { Request = request with { Revision = "v2" } } })
        {
            live = start;
            check(await Try(complete, () => live = changed) == null && !CaptionReview.CanDisplay(hit, changed),
                "suppress stale caption and queued preview");
            live = start;
            check(await Try(new(CaptionStatus.Unavailable), () => live = changed) == null,
                "suppress stale manual fallback");
        }
        live = start;
        var manual = await Try(new(CaptionStatus.Unavailable), () => live = start with { Manual = "Edited" });
        check(manual is { Text: "Edited", IsManual: true } && CaptionReview.CanDisplay(manual, live) &&
            !CaptionReview.CanDisplay(manual, start), "use latest manual text and invalidate on edit");
        foreach (var bad in new CaptionResult?[] { null, new(CaptionStatus.Denied, "Denied"), new(CaptionStatus.Unavailable, "Partial"),
            new(CaptionStatus.Incomplete, "Partial"), new((CaptionStatus)99, "Unexpected"),
            new(CaptionStatus.Complete, " "), new(CaptionStatus.Complete, new string('x', 501)) })
            check(await Try(bad!) == null, "no substitution for refusal, malformed or partial response");
        check(await Try(complete, () => throw new InvalidDataException()) == null, "provider failure stays blank");
        var delayed = new TaskCompletionSource<CaptionResult>(TaskCreationOptions.RunContinuationsAsynchronously);
        var old = CaptionReview.SuggestAsync(request, () => live, (_, _) => delayed.Task);
        var newer = request with { RequestId = "newer" };
        live = start with { Request = newer };
        var fresh = await CaptionReview.SuggestAsync(newer, () => live, (_, _) => Task.FromResult(complete));
        delayed.SetResult(complete);
        check(await old == null && CaptionReview.CanDisplay(fresh, live), "same photo, replacement wins");
        live = start;
        using var queued = new CancellationTokenSource();
        var ready = await CaptionReview.SuggestAsync(request, () => live, (_, _) => Task.FromResult(complete), queued.Token);
        check(CaptionReview.CanDisplay(ready, live), "queued completion starts valid");
        queued.Cancel();
        check(!CaptionReview.CanDisplay(ready, live), "cancel after completion invalidates queued preview");
        check((await Try(new(CaptionStatus.Complete, "\uFEFF A clock \u0085")))?.Text == "A clock" &&
              await Try(new(CaptionStatus.Complete, "\uFEFF\u0085")) == null, "normalize caption whitespace");
        live = start with { Manual = "\u0085 Saved \uFEFF" };
        var trimmed = await Try(new(CaptionStatus.Unavailable));
        check(trimmed is { Text: "Saved" } && CaptionReview.CanDisplay(trimmed, live), "normalize current manual caption");
        live = start;
        foreach (bool duringRead in new[] { true, false })
        {
            using var stopped = new CancellationTokenSource();
            try
            {
                await CaptionReview.SuggestAsync(request, () =>
                {
                    if (duringRead) stopped.Cancel();
                    return live;
                }, (_, _) => { stopped.Cancel(); throw new InvalidDataException(); }, stopped.Token);
                throw new Exception("Lost cancellation");
            }
            catch (OperationCanceledException error) when (error.CancellationToken == stopped.Token)
            { check(true, "cancellation wins over state read or provider failure"); }
        }
        using var stop = new CancellationTokenSource();
        var pending = new TaskCompletionSource<CaptionResult>(TaskCreationOptions.RunContinuationsAsynchronously);
        var first = CaptionReview.SuggestAsync(request, () => live, (_, _) => pending.Task, stop.Token);
        stop.Cancel();
        pending.SetResult(complete);
        try { await first; throw new Exception("accepted cancelled preview"); }
        catch (OperationCanceledException error) when (error.CancellationToken == stop.Token)
        { check(true, "suppress late provider completion after cancellation"); }
    }
}
