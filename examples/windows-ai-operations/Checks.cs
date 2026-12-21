#if SYNTHETIC
#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;
using LocalCaptions;
using Microsoft.Graphics.Imaging;
using Windows.Graphics.Imaging;
using Ready = Microsoft.Windows.AI.AIFeatureReadyState;
using Status = Microsoft.Windows.AI.Imaging.ImageDescriptionResultStatus;
using static Scenario;

// Test doubles only. The real projection check excludes this file entirely.
internal sealed class Scenario
{
    public static Scenario Current { get; private set; } = new();
    public Gates Gates = new(true, true, true, true, true);
    public SoftwareBitmap? Bitmap = new();
    public Ready Readiness = Ready.Ready;
    public Status StatusCode = Status.Complete;
    public string Text = "private synthetic draft";
    public string Trace = "";
    public string Fault = "";
    public string CancelAt = "";
    public readonly CancellationTokenSource Stop = new();

    public void Step(string name)
    {
        Trace += name;
        if (name == Fault) throw new InvalidOperationException(Text);
        if (name == CancelAt) Stop.Cancel();
    }

    static int count;
    static async Task Check(Outcome expected, string trace, Action<Scenario> arrange)
    {
        var s = Current = new();
        using var stop = s.Stop;
        arrange(s);
        var result = await Caption.DescribeAsync(s.Gates, s.Bitmap, stop.Token);
        if (result.State != expected || result.ToString() != expected.ToString() ||
            result.Draft != (expected == Outcome.Draft ? s.Text : null) || s.Trace != trace)
            throw new Exception($"Case {count + 1}: expected {expected}/{trace}, got {result.State}/{s.Trace}");
        count++;
    }

    public static async Task Main()
    {
        await Check(Outcome.Cancelled, "", s => s.Stop.Cancel());
        await Check(Outcome.Denied, "", s => s.Gates = s.Gates with { PolicyAllows = false });
        await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { PackagedProcess = false });
        await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { ManifestVerified = false });
        await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { RuntimeInitialized = false });
        await Check(Outcome.Unsupported, "", s => s.Gates = s.Gates with { QualifiedDeviceAndMarket = false });
        await Check(Outcome.InvalidInput, "", s => s.Bitmap = null);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap!.PixelWidth = 0);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap!.PixelHeight = 4097);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap!.BitmapPixelFormat = BitmapPixelFormat.Gray8);

        foreach (var (state, outcome) in new[] {
            (Ready.NotReady, Outcome.NotReady), (Ready.DisabledByUser, Outcome.Disabled),
            (Ready.CapabilityMissing, Outcome.Deployment), (Ready.OSUpdateNeeded, Outcome.UpdateNeeded),
            (Ready.NotSupportedOnCurrentSystem, Outcome.Unsupported),
            (Ready.NotCompatibleWithSystemHardware, Outcome.Unsupported), ((Ready)999, Outcome.Failed) })
            await Check(outcome, "probe;", s => s.Readiness = state);

        const string create = "probe;create;", wrap = create + "wrap;", run = wrap + "describe;";
        const string release = "closeInput;closeGenerator;";
        foreach (var (status, outcome) in new[] {
            (Status.BlockedByPolicy, Outcome.Denied), (Status.ImageHasTooMuchText, Outcome.TooMuchText),
            (Status.ImageBlockedByContentModeration, Outcome.Moderated),
            (Status.TextInImageBlockedByContentModeration, Outcome.Moderated),
            (Status.DescriptionTextBlockedByContentModeration, Outcome.Moderated),
            (Status.InProgress, Outcome.Failed), (Status.InternalError, Outcome.Failed), ((Status)999, Outcome.Failed) })
            await Check(outcome, run + release, s => s.StatusCode = status);

        await Check(Outcome.Failed, "probe;", s => s.Fault = "probe;");
        await Check(Outcome.Failed, create, s => s.Fault = "create;");
        await Check(Outcome.Failed, wrap + "closeGenerator;", s => s.Fault = "wrap;");
        await Check(Outcome.Failed, run + release, s => s.Fault = "describe;");
        await Check(Outcome.Cancelled, create + "closeGenerator;", s => s.CancelAt = "create;");
        await Check(Outcome.Cancelled, run + release, s => s.CancelAt = "describe;");
        await Check(Outcome.Cancelled, run + "read;" + release, s => s.CancelAt = "closeInput;");
        await Check(Outcome.Empty, run + "read;" + release, s => s.Text = " \t");
        await Check(Outcome.Draft, run + "read;" + release, s => s.Bitmap!.PixelWidth = 4096);
        Console.WriteLine($"PASS: {count} synthetic caption cases; no Windows AI calls.");
    }
}

internal sealed class Operation<T>(string step, T value)
{
    public async Task<T> AsTask(CancellationToken token)
    {
        if (token != Current.Stop.Token) Current.Step("wrongToken;");
        await Task.Yield();
        Current.Step(step);
        return value; // Deliberately complete even after cancellation.
    }
}

namespace Windows.Graphics.Imaging
{
    internal enum BitmapPixelFormat { Bgra8, Gray8 }
    internal sealed class SoftwareBitmap : IDisposable
    {
        public int PixelWidth = 80, PixelHeight = 60;
        public BitmapPixelFormat BitmapPixelFormat = BitmapPixelFormat.Bgra8;
        public void Dispose() => Current.Step("closedBorrowedBitmap;");
    }
}
namespace Microsoft.Graphics.Imaging
{
    internal sealed class ImageBuffer : IDisposable
    {
        public static ImageBuffer CreateForSoftwareBitmap(SoftwareBitmap bitmap)
        {
            Current.Step(bitmap == Current.Bitmap ? "wrap;" : "wrongBitmap;");
            return new();
        }
        public void Dispose() => Current.Step("closeInput;");
    }
}
namespace Microsoft.Windows.AI
{
    internal enum AIFeatureReadyState { Ready, NotReady, NotSupportedOnCurrentSystem,
        DisabledByUser, CapabilityMissing, NotCompatibleWithSystemHardware, OSUpdateNeeded }
}
namespace Microsoft.Windows.AI.Imaging
{
    internal enum ImageDescriptionKind { BriefDescription }
    internal enum ImageDescriptionResultStatus { Complete, InProgress, BlockedByPolicy,
        ImageBlockedByContentModeration, TextInImageBlockedByContentModeration,
        DescriptionTextBlockedByContentModeration, ImageHasTooMuchText, InternalError }
    internal sealed class ImageDescriptionResult
    {
        public ImageDescriptionResultStatus Status => Current.StatusCode;
        public string Description { get { Current.Step("read;"); return Current.Text; } }
    }
    internal sealed class ImageDescriptionGenerator : IDisposable
    {
        public static Ready GetReadyState() { Current.Step("probe;"); return Current.Readiness; }
        public static Operation<ImageDescriptionGenerator> CreateAsync() => new("create;", new());
        public Operation<ImageDescriptionResult> DescribeAsync(ImageBuffer input, ImageDescriptionKind kind, object? options)
            => new(options is null ? "describe;" : "changedFilters;", new());
        public void Dispose() => Current.Step("closeGenerator;");
    }
}
#endif
