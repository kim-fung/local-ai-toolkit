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
using Response = Microsoft.Windows.AI.Text.LanguageModelResponseStatus;
using static Scenario;

// Test doubles only. The real projection check excludes this file entirely.
internal sealed class Scenario
{
    public static Scenario Current { get; private set; } = new();
    public Gates Gates;
    public Feature Requested;
    public SoftwareBitmap? Bitmap = new();
    public Ready Readiness = Ready.Ready;
    public Status StatusCode = Status.Complete;
    public Response ResponseCode = Response.Complete;
    public string? Prompt = "Draft a reminder for the book club.";
    public string DenyAt = "";
    public string Text = "private synthetic draft";
    public string Trace = "";
    public string Fault = "";
    public string CancelAt = "";
    public readonly CancellationTokenSource Stop = new();

    public void Step(string name)
    {
        Trace += name;
        if (name == DenyAt) throw new UnauthorizedAccessException(Text);
        if (name == Fault) throw new InvalidOperationException(Text);
        if (name == CancelAt) Stop.Cancel();
    }

    static int count;
    static async Task Check(Outcome expected, string trace, Action<Scenario> arrange, Feature feature = Feature.Description)
    {
        var s = Current = new() { Requested = feature, Gates = new(true, true, true, true, true, feature, feature) };
        using var stop = s.Stop;
        arrange(s);
        (Outcome state, string? draft, string label) result;
        if (feature == Feature.Recognition)
        {
            var value = await Recognition.ReadAsync(s.Gates, s.Bitmap, stop.Token);
            result = (value.State, value.Draft, value.ToString());
        }
        else if (feature == Feature.Generation)
        {
            var value = await TextDraft.GenerateAsync(s.Gates, s.Prompt, stop.Token);
            result = (value.State, value.Draft, value.ToString());
        }
        else
        {
            var value = await Caption.DescribeAsync(s.Gates, s.Bitmap, stop.Token);
            result = (value.State, value.Draft, value.ToString());
        }
        if (result.state != expected || result.label != expected.ToString() ||
            result.draft != (expected == Outcome.Draft ? s.Text : null) || s.Trace != trace)
            throw new Exception($"Case {count + 1}: expected {expected}/{trace}, got {result.state}/{s.Trace}");
        count++;
    }

    public static Ready Probe(Feature feature)
    {
        Current.Step(Current.Requested == feature ? "probe;" : "wrongFeature;");
        return Current.Readiness;
    }

    static async Task Common(Feature feature)
    {
        var other = feature == Feature.Description ? Feature.Generation : Feature.Description;
        await Check(Outcome.Cancelled, "", s => s.Stop.Cancel(), feature);
        await Check(Outcome.Denied, "", s => s.Gates = s.Gates with { PolicyAllows = false }, feature);
        await Check(Outcome.Denied, "", s => s.Gates = s.Gates with { UserConsentedTo = Feature.None }, feature);
        await Check(Outcome.Denied, "", s => s.Gates = s.Gates with { UserConsentedTo = other }, feature);
        await Check(Outcome.Unsupported, "", s => s.Gates = s.Gates with { QualifiedFor = other }, feature);
        await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { PackagedProcess = false }, feature);
        await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { ManifestVerified = false }, feature);
        await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { RuntimeInitialized = false }, feature);
        await Check(Outcome.Unsupported, "", s => s.Gates = s.Gates with { QualifiedDeviceAndMarket = false }, feature);

        foreach (var (state, outcome) in new[] {
            (Ready.NotReady, Outcome.NotReady), (Ready.DisabledByUser, Outcome.Disabled),
            (Ready.CapabilityMissing, Outcome.Deployment), (Ready.OSUpdateNeeded, Outcome.UpdateNeeded),
            (Ready.NotSupportedOnCurrentSystem, Outcome.Unsupported),
            (Ready.NotCompatibleWithSystemHardware, Outcome.Unsupported), ((Ready)999, Outcome.Failed) })
            await Check(outcome, "probe;", s => s.Readiness = state, feature);
    }

    public static async Task Main(string[] args)
    {
        if (args is ["identity"])
        {
            // Negative control only. Never use this runner's identity to authorize another process.
            if (ProcessIdentity.HasPackage() != false)
            {
                Console.WriteLine("UNSUPPORTED: cannot confirm an unpackaged process; stopping before AI.");
                Environment.ExitCode = 2;
                return;
            }
            foreach (var feature in new[] { Feature.Description, Feature.Generation, Feature.Recognition })
                await Check(Outcome.Deployment, "", s => s.Gates = s.Gates with { PackagedProcess = false }, feature);
            Console.WriteLine("PASS: runner has no package identity; three synthetic paths rejected before readiness.");
            return;
        }
        await Common(Feature.Description);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap = null);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap!.PixelWidth = 0);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap!.PixelHeight = 4097);
        await Check(Outcome.InvalidInput, "", s => s.Bitmap!.BitmapPixelFormat = BitmapPixelFormat.Gray8);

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
        count = 0;
        await Common(Feature.Generation);
        await TextCases();
        Console.WriteLine($"PASS: {count} synthetic text cases; no Windows AI calls.");
        count = 0;
        await Common(Feature.Recognition);
        await RecognitionCases();
        Console.WriteLine($"PASS: {count} synthetic recognition cases; no Windows AI calls.");
    }

    static async Task RecognitionCases()
    {
        static Task Test(Outcome expected, string trace, Action<Scenario> arrange) => Check(expected, trace, arrange, Feature.Recognition);
        const string create = "probe;create;", run = create + "wrap;recognize;", close = "closeInput;closeRecognizer;";
        await Test(Outcome.InvalidInput, "", s => s.Bitmap = null);
        await Test(Outcome.InvalidInput, "", s => s.Bitmap!.PixelHeight = 4097);
        await Test(Outcome.InvalidInput, "", s => s.Bitmap!.BitmapPixelFormat = BitmapPixelFormat.Gray8);
        await Test(Outcome.Cancelled, "probe;", s => s.CancelAt = "probe;");
        await Test(Outcome.Cancelled, create + "closeRecognizer;", s => s.CancelAt = "create;");
        await Test(Outcome.Cancelled, run + close, s => s.CancelAt = "recognize;");
        await Test(Outcome.Cancelled, run + "read;" + close, s => s.CancelAt = "closeInput;");
        await Test(Outcome.Failed, run + close, s => s.Fault = "recognize;");
        await Test(Outcome.Denied, run + close, s => s.DenyAt = "recognize;");
        await Test(Outcome.Empty, run + "read;" + close, s => s.Text = " ");
        await Test(Outcome.Draft, run + "read;" + close, s => s.Text = "Tea 2\nTotal 4.00");
    }

    static async Task TextCases()
    {
        static Task Test(Outcome expected, string trace, Action<Scenario> arrange) => Check(expected, trace, arrange, Feature.Generation);
        foreach (var input in new[] { null, " \t", "a\0b" })
            await Test(Outcome.InvalidInput, "", s => s.Prompt = input);
        await Test(Outcome.TooMuchText, "", s => s.Prompt = new string('a', 4097));
        const string create = "probe;create;", run = create + "generate;", close = "closeModel;";
        foreach (var (status, outcome) in new[] {
            (Response.BlockedByPolicy, Outcome.Denied), (Response.PromptLargerThanContext, Outcome.TooMuchText),
            (Response.PromptBlockedByContentModeration, Outcome.Moderated),
            (Response.ResponseBlockedByContentModeration, Outcome.Moderated),
            (Response.UnsupportedLanguage, Outcome.Unsupported), (Response.LanguageMismatch, Outcome.Unsupported),
            (Response.InProgress, Outcome.Failed), (Response.Error, Outcome.Failed),
            (Response.IncompatibleLowRankAdapter, Outcome.Failed), (Response.InsufficientVideoRam, Outcome.Failed),
            (Response.BlockedByGameMode, Outcome.Failed), ((Response)999, Outcome.Failed) })
            await Test(outcome, run + close, s => s.ResponseCode = status);
        await Test(Outcome.Failed, "probe;", s => s.Fault = "probe;");
        await Test(Outcome.Failed, create, s => s.Fault = "create;");
        await Test(Outcome.Denied, run + close, s => s.DenyAt = "generate;");
        await Test(Outcome.Failed, run + close, s => s.Fault = "generate;");
        await Test(Outcome.Failed, run + "read;" + close, s => s.Fault = close);
        await Test(Outcome.Cancelled, "probe;", s => s.CancelAt = "probe;");
        await Test(Outcome.Cancelled, create + close, s => s.CancelAt = "create;");
        await Test(Outcome.Cancelled, run + close, s => s.CancelAt = "generate;");
        await Test(Outcome.Cancelled, run + "read;" + close, s => s.CancelAt = close);
        await Test(Outcome.Empty, run + "read;" + close, s => s.Text = " \t");
        await Test(Outcome.Draft, run + "read;" + close, s => s.Prompt = new string('a', 4096));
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
    internal sealed record RecognizedLine(string Text);
    internal sealed class RecognizedText
    {
        public RecognizedLine[] Lines
        {
            get
            {
                Current.Step("read;");
                return Array.ConvertAll(Current.Text.Split('\n'), text => new RecognizedLine(text));
            }
        }
    }
    internal sealed class TextRecognizer : IDisposable
    {
        public static Ready GetReadyState() => Probe(Feature.Recognition);
        public static Operation<TextRecognizer> CreateAsync() => new("create;", new());
        public Operation<RecognizedText> RecognizeTextFromImageAsync(ImageBuffer input) => new("recognize;", new());
        public void Dispose() => Current.Step("closeRecognizer;");
    }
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
        public static Ready GetReadyState() => Probe(Feature.Description);
        public static Operation<ImageDescriptionGenerator> CreateAsync() => new("create;", new());
        public Operation<ImageDescriptionResult> DescribeAsync(ImageBuffer input, ImageDescriptionKind kind, object? options)
            => new(options is null ? "describe;" : "changedFilters;", new());
        public void Dispose() => Current.Step("closeGenerator;");
    }
}
namespace Microsoft.Windows.AI.Text
{
    internal enum LanguageModelResponseStatus { Complete, InProgress, BlockedByPolicy, PromptLargerThanContext,
        PromptBlockedByContentModeration, ResponseBlockedByContentModeration, Error, IncompatibleLowRankAdapter,
        UnsupportedLanguage, LanguageMismatch, InsufficientVideoRam, BlockedByGameMode }
    internal sealed class LanguageModelResponseResult
    {
        public Response Status => Current.ResponseCode;
        public string Text { get { Current.Step("read;"); return Current.Text; } }
    }
    internal sealed class LanguageModel : IDisposable
    {
        public static Ready GetReadyState() => Probe(Feature.Generation);
        public static Operation<LanguageModel> CreateAsync() => new("create;", new());
        public Operation<LanguageModelResponseResult> GenerateResponseAsync(string prompt)
            => new(prompt == Current.Prompt ? "generate;" : "wrongPrompt;", new());
        public void Dispose() => Current.Step("closeModel;");
    }
}
#endif
