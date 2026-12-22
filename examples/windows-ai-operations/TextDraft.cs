#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Windows.AI.Text;

namespace LocalCaptions;

internal sealed class TextDraft
{
    public Outcome State { get; }
    public string? Draft { get; }
    private TextDraft(Outcome state, string? draft = null) => (State, Draft) = (state, draft);
    public override string ToString() => State.ToString();

    public static async Task<TextDraft> GenerateAsync(Gates gates, string? prompt, CancellationToken token)
    {
        if (gates.Check(Feature.Generation, token) is Outcome blocked) return new(blocked);
        if (string.IsNullOrWhiteSpace(prompt) || prompt.Contains('\0')) return new(Outcome.InvalidInput);
        if (prompt.Length > 4096) return new(Outcome.TooMuchText);
        try
        {
            var result = await RunAsync(prompt, token);
            return token.IsCancellationRequested ? new(Outcome.Cancelled) : result;
        }
        catch (Exception) when (token.IsCancellationRequested) { return new(Outcome.Cancelled); }
        catch (UnauthorizedAccessException) { return new(Outcome.Denied); }
        catch (Exception) { return new(Outcome.Failed); }
    }

    private static async Task<TextDraft> RunAsync(string prompt, CancellationToken token)
    {
        if (Gates.CheckReadiness(LanguageModel.GetReadyState()) is Outcome blocked) return new(blocked);
        token.ThrowIfCancellationRequested();
        using var model = await LanguageModel.CreateAsync().AsTask(token);
        token.ThrowIfCancellationRequested();
        // Keep platform filters and ignore progress. Read text only after final status.
        var result = await model.GenerateResponseAsync(prompt).AsTask(token);
        token.ThrowIfCancellationRequested();
        switch (result.Status)
        {
            case LanguageModelResponseStatus.Complete:
                var text = result.Text;
                return string.IsNullOrWhiteSpace(text) ? new(Outcome.Empty) : new(Outcome.Draft, text);
            case LanguageModelResponseStatus.BlockedByPolicy: return new(Outcome.Denied);
            case LanguageModelResponseStatus.PromptLargerThanContext: return new(Outcome.TooMuchText);
            case LanguageModelResponseStatus.PromptBlockedByContentModeration:
            case LanguageModelResponseStatus.ResponseBlockedByContentModeration: return new(Outcome.Moderated);
            case LanguageModelResponseStatus.UnsupportedLanguage:
            case LanguageModelResponseStatus.LanguageMismatch: return new(Outcome.Unsupported);
            default: return new(Outcome.Failed);
        }
    }
}
