namespace LocalPipeline;

// Only the trusted host resolves a photo ID to pixels. Keep saved text separate from a preview.
public sealed record CaptionRequest(string RequestId, string Account, string PhotoId, string Revision);
public sealed record CaptionState(CaptionRequest Request, bool Allowed, string? Manual);
public enum CaptionStatus { Incomplete, Complete, Denied, Unavailable }
public sealed record CaptionResult(CaptionStatus Status, string? Text = null);
public sealed class CaptionPreview
{
    internal CaptionPreview(CaptionRequest request, string text, bool manual, CancellationToken cancellation)
        => (Request, Text, IsManual, Cancellation) = (request, text, manual, cancellation);

    public CaptionRequest Request { get; }
    public string Text { get; }
    public bool IsManual { get; }
    internal CancellationToken Cancellation { get; }
}

public static class CaptionReview
{
    private static bool Valid(string? id) => id is { Length: <= 256 } && !string.IsNullOrWhiteSpace(id);

    // Call again on the display thread if a completed result has been queued.
    public static bool CanDisplay(CaptionPreview? preview, CaptionState? current) =>
        current is { Allowed: true, Request: not null } && preview is not null &&
        !preview.Cancellation.IsCancellationRequested && preview.Request == current.Request &&
        (!preview.IsManual || preview.Text == Normalize(current.Manual));

    private static bool ValidRequest(CaptionRequest? value) => value is not null &&
        Valid(value.RequestId) && Valid(value.Account) && Valid(value.PhotoId) && Valid(value.Revision);

    private static string? Normalize(string? text)
    {
        if (text is not { Length: > 0 and <= 500 }) return null;
        static bool Space(char c) => char.IsWhiteSpace(c) || c == '\uFEFF';
        int first = 0, end = text.Length;
        while (first < end && Space(text[first])) first++;
        while (end > first && Space(text[end - 1])) end--;
        return first == end ? null : text[first..end];
    }

    public static async Task<CaptionPreview?> SuggestAsync(CaptionRequest request,
        Func<CaptionState?> current, Func<CaptionRequest, CancellationToken, Task<CaptionResult>> provider,
        CancellationToken cancellation = default)
    {
        ArgumentNullException.ThrowIfNull(current);
        ArgumentNullException.ThrowIfNull(provider);
        cancellation.ThrowIfCancellationRequested();
        if (!ValidRequest(request)) throw new ArgumentException("Invalid caption request.", nameof(request));
        CaptionState? Authorized()
        {
            cancellation.ThrowIfCancellationRequested();
            CaptionState? state;
            try { state = current(); }
            catch (Exception) { cancellation.ThrowIfCancellationRequested(); return null; }
            cancellation.ThrowIfCancellationRequested();
            return state is { Allowed: true } && state.Request == request ? state : null;
        }
        if (Authorized() is null) return null;
        CaptionResult result;
        try
        {
            result = await provider(request, cancellation).ConfigureAwait(false);
        }
        catch (Exception) when (cancellation.IsCancellationRequested)
        {
            throw new OperationCanceledException(cancellation);
        }
        catch (Exception)
        {
            // Unknown provider effects: leave the preview blank and never retry.
            return null;
        }
        var live = Authorized();
        if (live is null) return null;
        return result switch
        {
            { Status: CaptionStatus.Complete } when Normalize(result.Text) is { } text => new(request, text, false, cancellation),
            { Status: CaptionStatus.Unavailable, Text: null } when Normalize(live.Manual) is { } manual => new(request, manual, true, cancellation),
            _ => null
        };
    }
}
