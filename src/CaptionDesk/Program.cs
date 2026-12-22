using LocalPipeline;

// A synthetic editor. No file reads, model, IPC or automatic saves.
var first = new CaptionRequest("first", "editor", "clock", "v1");
var live = new CaptionState(first, true, "Clock");
var pending = new TaskCompletionSource<CaptionResult>(TaskCreationOptions.RunContinuationsAsynchronously);
var suggestion = CaptionReview.SuggestAsync(first, () => live, (_, _) => pending.Task);

// A new selection takes ownership before the slow provider completes.
var second = first with { RequestId = "second", PhotoId = "sign" };
live = new CaptionState(second, true, "Red sign");
pending.SetResult(new CaptionResult(CaptionStatus.Complete, "Clock on a wall"));
Console.WriteLine(await suggestion is null ? "Stale preview suppressed" : "Unexpected stale result");

var preview = await CaptionReview.SuggestAsync(second, () => live,
    (_, _) => Task.FromResult(new CaptionResult(CaptionStatus.Unavailable)));
if (preview is not null && CaptionReview.CanDisplay(preview, live))
    Console.WriteLine($"{(preview.IsManual ? "Manual" : "Suggestion")}: {preview.Text}");
live = live with { Allowed = false };
Console.WriteLine(CaptionReview.CanDisplay(preview, live) ? "Unexpected access" : "Preview cleared");
