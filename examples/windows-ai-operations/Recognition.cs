#nullable enable
using System;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Graphics.Imaging;
using Microsoft.Windows.AI.Imaging;
using Windows.Graphics.Imaging;

namespace LocalCaptions;

internal sealed class Recognition
{
    public Outcome State { get; }
    public string? Draft { get; }
    private Recognition(Outcome state, string? draft = null) => (State, Draft) = (state, draft);
    public override string ToString() => State.ToString();

    public static async Task<Recognition> ReadAsync(Gates gates, SoftwareBitmap? bitmap, CancellationToken token)
    {
        if (gates.Check(Feature.Recognition, token) is Outcome blocked) return new(blocked);
        try
        {
            if (bitmap is null || !Gates.Accepts(bitmap)) return new(Outcome.InvalidInput);
            var result = await RunAsync(bitmap, token);
            return token.IsCancellationRequested ? new(Outcome.Cancelled) : result;
        }
        catch (Exception) when (token.IsCancellationRequested) { return new(Outcome.Cancelled); }
        catch (UnauthorizedAccessException) { return new(Outcome.Denied); }
        catch (Exception) { return new(Outcome.Failed); }
    }

    private static async Task<Recognition> RunAsync(SoftwareBitmap bitmap, CancellationToken token)
    {
        if (Gates.CheckReadiness(TextRecognizer.GetReadyState()) is Outcome blocked) return new(blocked);
        token.ThrowIfCancellationRequested();
        using var recognizer = await TextRecognizer.CreateAsync().AsTask(token);
        token.ThrowIfCancellationRequested();
        using var input = ImageBuffer.CreateForSoftwareBitmap(bitmap);
        token.ThrowIfCancellationRequested();
        var result = await recognizer.RecognizeTextFromImageAsync(input).AsTask(token);
        token.ThrowIfCancellationRequested();
        var text = new StringBuilder();
        foreach (var line in result.Lines)
        {
            token.ThrowIfCancellationRequested();
            if (text.Length != 0) text.Append('\n');
            text.Append(line.Text);
        }
        var draft = text.ToString();
        return string.IsNullOrWhiteSpace(draft) ? new(Outcome.Empty) : new(Outcome.Draft, draft);
    }
}
