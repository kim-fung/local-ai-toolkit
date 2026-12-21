using System;
using System.Threading;
using System.Threading.Tasks;
using DesktopOcr;

static void Check(bool condition, string name)
{
    if (!condition) throw new InvalidOperationException(name);
}

static void CheckIdentity(IdentityStatus expected, int first, uint required, int? second = null,
    uint? returned = null, bool terminate = true)
{
    int count = 0;
    int Fake(ref uint length, char[]? buffer)
    {
        if (++count == 1)
        {
            Check(length == 0 && buffer == null, "identity sizing arguments");
            length = required;
            return first;
        }
        Check(count == 2 && length == required && buffer?.Length == required, "identity fill arguments");
        Array.Fill(buffer!, 'x');
        if (terminate) buffer![^1] = '\0';
        length = returned ?? required;
        return second ?? throw new InvalidOperationException("unexpected fill");
    }
    Check(IdentityProbe.Check(Fake) == expected && count == (second.HasValue ? 2 : 1),
        $"identity decision: {first}, {required}, {second}, {returned}");
}

CheckIdentity(IdentityStatus.Present, 122, 31, 0);
CheckIdentity(IdentityStatus.Present, 122, 128, 0);
CheckIdentity(IdentityStatus.Missing, 15700, 0);
CheckIdentity(IdentityStatus.Missing, 122, 40, 15700);
foreach (uint size in new uint[] { 0, 1, 30, 129, uint.MaxValue })
    CheckIdentity(IdentityStatus.Unknown, 122, size);
CheckIdentity(IdentityStatus.Unknown, 0, 40);
CheckIdentity(IdentityStatus.Unknown, 50, 40);
CheckIdentity(IdentityStatus.Unknown, 122, 40, 50);
CheckIdentity(IdentityStatus.Unknown, 122, 40, 122);
CheckIdentity(IdentityStatus.Unknown, 122, 40, 0, 39);
CheckIdentity(IdentityStatus.Unknown, 122, 40, 0, 41);
CheckIdentity(IdentityStatus.Unknown, 122, 40, 0, terminate: false);
Check(IdentityProbe.Check((ref uint length, char[]? buffer) => throw new EntryPointNotFoundException())
    == IdentityStatus.Unknown, "unsupported identity API");
Console.WriteLine("PASS: synthetic identity sizing, fill, missing, unsupported and malformed responses");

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
Check(scan.IsBusy && !scan.CanRead, "replacement prematurely enabled Read");
Expect(ScanState.Ready);
Check(scan.ReadAsync("en-US").IsCompletedSuccessfully, "replacement read queued behind old provider");
Check(calls == 1, $"overlapping provider after replacement: expected 1 call, got {calls}");
Expect(ScanState.Ready);
late.SetResult("previous image");
await old;
Check(!scan.IsBusy && scan.CanRead, "replacement not readable after provider exit");
Expect(ScanState.Ready);
Check(calls == 1, "replacement started automatically");
await scan.ReadAsync("en-US");
Expect(ScanState.Success, "pixel 9");
await scan.ReadAsync("blank");
Expect(ScanState.Empty);

late = new(TaskCreationOptions.RunContinuationsAsynchronously);
var pending = scan.ReadAsync("slow");
scan.Cancel();
Check(observed.IsCancellationRequested, "provider not signalled");
Check(scan.IsBusy && !scan.CanRead, "cancel prematurely enabled Retry");
Expect(ScanState.Cancelled);
var atCancel = calls;
for (int i = 0; i < 1000; i++)
{
    Check(scan.ReadAsync("slow").IsCompletedSuccessfully, "retry queued during cancellation");
    scan.Cancel();
}
Check(calls == atCancel, "rapid retries started additional providers");
late.SetResult("cancelled text");
await pending;
Check(!scan.IsBusy && scan.CanRead, "retry disabled after cancelled completion");
Expect(ScanState.Cancelled);
Check(calls == atCancel, "queued retry started after cancellation");
await scan.ReadAsync("en-US");
Expect(ScanState.Success, "pixel 9");

late = new(TaskCreationOptions.RunContinuationsAsynchronously);
var failing = scan.ReadAsync("slow");
scan.Replace(1, 1, [4]);
scan.Replace(1, 1, [9]);
late.SetException(new Exception("late failure"));
await failing;
Check(!scan.IsBusy && scan.CanRead, "late failure retained the slot");
Expect(ScanState.Ready);
Console.WriteLine("PASS: single flight, no queued retries, late success and failure discarded");
await scan.ReadAsync("offline");
Expect(ScanState.Unavailable);
await scan.ReadAsync("small-engine");
Expect(ScanState.InvalidImage);
var rejectedAt = calls;
var retryEnabled = scan.CanRead;
await scan.ReadAsync("en-US");
Check(!retryEnabled && calls == rejectedAt, $"invalid image retry enabled: {retryEnabled}, extra calls: {calls - rejectedAt}");
Expect(ScanState.InvalidImage);
scan.Replace(1, 1, [6]);
Expect(ScanState.Ready);
Check(scan.CanRead, "valid replacement did not enable Read");
await scan.ReadAsync("en-US");
Expect(ScanState.Success, "pixel 6");
await scan.ReadAsync("missing");
Expect(ScanState.LanguageUnavailable);
await scan.ReadAsync("error");
Expect(ScanState.Failed);
await scan.ReadAsync("en-US");
Expect(ScanState.Success, "pixel 6");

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
Check(!scan.CanRead, "read enabled without selection");
Expect(ScanState.NoImage);
Console.WriteLine("PASS: synthetic replacement, duplicate, snapshot, blank, cancel, readiness, language, failure, retry, bounds and copy eligibility");
