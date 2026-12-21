using System;
using System.Threading;
using System.Threading.Tasks;
using DesktopOcr;

static void Check(bool condition, string name)
{
    if (!condition) throw new InvalidOperationException(name);
}

var calls = 0;
var late = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously);
CancellationToken observed = default;
var scan = new ScanSession((image, language, token) =>
{
    calls++;
    observed = token;
    return language switch
    {
        "slow" => late.Task, // ignores cancellation like a late native completion
        "missing" => throw new LanguageUnavailableException(),
        "offline" => throw new OcrUnavailableException(),
        "small-engine" => throw new ImageTooLargeException(),
        "error" => Task.FromException<string>(new Exception("sensitive details")),
        "blank" => Task.FromResult(" \r\n"),
        _ => Task.FromResult($"pixel {image.Pixels.Span[0]}")
    };
});

void Expect(ScanState expected, string? text = null)
{
    Check(scan.State == expected, $"expected {expected}, got {scan.State}");
    Check(scan.Text == text && scan.CanCopy == (text != null), $"copy eligibility in {expected}");
}

Expect(ScanState.NoImage);
scan.Replace(1, 1, [7]);
Expect(ScanState.Ready);
var old = scan.ReadAsync("slow");
Expect(ScanState.Reading);
await scan.ReadAsync("duplicate");
Check(calls == 1, "duplicate request started");
byte[] pixels = [9];
scan.Replace(1, 1, pixels);
pixels[0] = 0;
Check(observed.IsCancellationRequested, "replacement did not cancel");
Expect(ScanState.Ready);
await scan.ReadAsync("en-US");
late.SetResult("previous image");
await old;
Expect(ScanState.Success, "pixel 9");
await scan.ReadAsync("blank");
Expect(ScanState.Empty);

late = new(TaskCreationOptions.RunContinuationsAsynchronously);
var pending = scan.ReadAsync("slow");
scan.Cancel();
Check(observed.IsCancellationRequested, "provider not signalled");
Expect(ScanState.Cancelled);
late.SetResult("cancelled text");
await pending;
Expect(ScanState.Cancelled);
await scan.ReadAsync("offline");
Expect(ScanState.Unavailable);
await scan.ReadAsync("small-engine");
Expect(ScanState.InvalidImage);
await scan.ReadAsync("missing");
Expect(ScanState.LanguageUnavailable);
await scan.ReadAsync("error");
Expect(ScanState.Failed);
await scan.ReadAsync("en-US");
Expect(ScanState.Success, "pixel 9");

var before = calls;
scan.Replace(2, 2, [0]);
Expect(ScanState.InvalidImage);
foreach (var (w, h) in new[] { (0, 1), (1, -1), (4097, 1), (4096, 4096), (int.MaxValue, int.MaxValue) })
{
    Check(!GrayImage.Fits(w, h), "dimension budget");
    scan.Replace(w, h, [0]);
    await scan.ReadAsync("en-US");
    Expect(ScanState.InvalidImage);
}
Check(calls == before && GrayImage.Fits(4096, 2048), "invalid input reached provider or boundary rejected");
scan.Clear();
Expect(ScanState.NoImage);
Console.WriteLine("PASS: synthetic replacement, duplicate, snapshot, blank, cancel, readiness, language, failure, retry, bounds and copy eligibility");
