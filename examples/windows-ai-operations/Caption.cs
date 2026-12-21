#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Graphics.Imaging;
using Microsoft.Windows.AI;
using Microsoft.Windows.AI.Imaging;
using Windows.Graphics.Imaging;

namespace LocalCaptions;

// Evidence supplied by the installed host. Unknown checks default to false.
internal readonly record struct Gates(bool PackagedProcess, bool ManifestVerified,
    bool RuntimeInitialized, bool QualifiedDeviceAndMarket, bool PolicyAllows);

internal enum Outcome
{
    Failed, Draft, Cancelled, InvalidInput, Deployment, Unsupported, UpdateNeeded,
    NotReady, Disabled, Denied, Moderated, TooMuchText, Empty
}

internal sealed class Caption
{
    public Outcome State { get; }
    public string? Draft { get; }
    private Caption(Outcome state, string? draft = null) => (State, Draft) = (state, draft);
    public override string ToString() => State.ToString();

    // Borrow the bitmap until this task settles. Serialize requests in the host.
    public static async Task<Caption> DescribeAsync(Gates gates, SoftwareBitmap? bitmap, CancellationToken token)
    {
        if (token.IsCancellationRequested) return new(Outcome.Cancelled);
        if (!gates.PolicyAllows) return new(Outcome.Denied);
        if (!gates.PackagedProcess || !gates.ManifestVerified || !gates.RuntimeInitialized)
            return new(Outcome.Deployment);
        if (!gates.QualifiedDeviceAndMarket) return new(Outcome.Unsupported);
        try
        {
            if (bitmap is null || bitmap.PixelWidth <= 0 || bitmap.PixelHeight <= 0 ||
                bitmap.PixelWidth > 4096 || bitmap.PixelHeight > 4096 ||
                bitmap.BitmapPixelFormat != BitmapPixelFormat.Bgra8) return new(Outcome.InvalidInput);
            var result = await GenerateAsync(bitmap, token);
            return token.IsCancellationRequested ? new(Outcome.Cancelled) : result;
        }
        catch (Exception) when (token.IsCancellationRequested) { return new(Outcome.Cancelled); }
        catch (UnauthorizedAccessException) { return new(Outcome.Denied); }
        catch (Exception) { return new(Outcome.Failed); } // No native diagnostics in caller output.
    }

    private static async Task<Caption> GenerateAsync(SoftwareBitmap bitmap, CancellationToken token)
    {
        switch (ImageDescriptionGenerator.GetReadyState())
        {
            case AIFeatureReadyState.Ready: break;
            case AIFeatureReadyState.NotReady: return new(Outcome.NotReady);
            case AIFeatureReadyState.DisabledByUser: return new(Outcome.Disabled);
            case AIFeatureReadyState.CapabilityMissing: return new(Outcome.Deployment);
            case AIFeatureReadyState.OSUpdateNeeded: return new(Outcome.UpdateNeeded);
            case AIFeatureReadyState.NotCompatibleWithSystemHardware:
            case AIFeatureReadyState.NotSupportedOnCurrentSystem: return new(Outcome.Unsupported);
            default: return new(Outcome.Failed);
        }
        token.ThrowIfCancellationRequested();
        using var generator = await ImageDescriptionGenerator.CreateAsync().AsTask(token);
        token.ThrowIfCancellationRequested();
        using var input = ImageBuffer.CreateForSoftwareBitmap(bitmap);
        token.ThrowIfCancellationRequested();
        // Default content filters. Never forward intermediate strings.
        var result = await generator.DescribeAsync(input, ImageDescriptionKind.BriefDescription, null).AsTask(token);
        token.ThrowIfCancellationRequested();
        switch (result.Status)
        {
            case ImageDescriptionResultStatus.Complete:
                var text = result.Description;
                return string.IsNullOrWhiteSpace(text) ? new(Outcome.Empty) : new(Outcome.Draft, text);
            case ImageDescriptionResultStatus.BlockedByPolicy: return new(Outcome.Denied);
            case ImageDescriptionResultStatus.ImageBlockedByContentModeration:
            case ImageDescriptionResultStatus.TextInImageBlockedByContentModeration:
            case ImageDescriptionResultStatus.DescriptionTextBlockedByContentModeration: return new(Outcome.Moderated);
            case ImageDescriptionResultStatus.ImageHasTooMuchText: return new(Outcome.TooMuchText);
            default: return new(Outcome.Failed);
        }
    }
}
