using System;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;

public partial class Explorer
{
    CancellationTokenSource? request;
    Func<string, CancellationToken, Task<string>> generate = (json, token) =>
        Semantic.Run("answer.ps1", json, TimeSpan.FromSeconds(120), token);

    void ClearAnswer()
    {
        request?.Cancel();
        request = null;
        Answer.Clear();
        Answer.Visibility = Visibility.Collapsed;
        Ask.Content = "_Ask local Qwen";
        Ask.IsEnabled = false;
    }

    // Only accept complete, single-line location or start-time statements. No free-form claims.
    bool Supported(string question, Passage p)
    {
        if (!Current.Sources.Any(s => ReferenceEquals(s, p.Source)) ||
            !ReferenceEquals(Results.SelectedItem, p) || Query.Text.Trim() != question ||
            p.Offset != 0 && p.Source.Text[p.Offset - 1] != '\n' ||
            !p.Source.Text.AsSpan(p.Offset).StartsWith(p.Text, StringComparison.Ordinal)) return false;
        int end = p.Offset + p.Text.Length;
        if (end < p.Source.Text.Length && p.Source.Text[end] != '\n') return false;
        const RegexOptions flags = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant | RegexOptions.NonBacktracking;
        var where = Regex.Match(question, @"\AWhere is ([a-z0-9][a-z0-9 -]*)\?\z", flags);
        var match = where.Success ? where : Regex.Match(question, @"\AWhen does ([a-z0-9][a-z0-9 -]*) start\?\z", flags);
        if (!match.Success) return false;
        var prefix = match.Groups[1].Value + (where.Success ? " is " : " starts ");
        // Prepositions alone cannot distinguish a venue from a date or time.
        const string venue = @"\Ain ([a-z]+ Hall|Room [1-9][0-9]{0,3})\.\z";
        const string time = @"\Aat (noon|midnight|([01][0-9]|2[0-3]):[0-5][0-9])\.\z";
        return p.Text.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) &&
            Regex.IsMatch(p.Text[prefix.Length..], where.Success ? venue : time, flags);
    }

    async void AskClick(object sender, RoutedEventArgs e) => await AskSelected();

    async Task AskSelected()
    {
        if (request != null)
        {
            ClearAnswer();
            Ask.IsEnabled = true;
            Status.Text = "Cancelled. Search results are still available.";
            return;
        }
        if (Results.SelectedItem is not Passage p || lifetime.IsCancellationRequested) return;
        ClearAnswer();
        Ask.IsEnabled = true;
        string question = Query.Text.Trim();
        if (!Supported(question, p))
        {
            Status.Text = "No answer. Select a matching one-line statement for ‘Where is …?’ or ‘When does … start?’";
            return;
        }
        using var operation = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
        request = operation;
        Ask.Content = "Cancel _answer";
        Status.Text = "Checking local Qwen and generating from the selected passage only…";
        try
        {
            var json = await generate(JsonSerializer.Serialize(new[] { question, p.Text }), operation.Token);
            if (operation.IsCancellationRequested || request != operation) return;
            if (!Supported(question, p) || JsonSerializer.Deserialize<string>(json) != p.Text)
            {
                Status.Text = "No answer. Qwen did not reproduce the current passage exactly. Check the source.";
                return;
            }
            Answer.Text = $"Qwen extract · {p.Citation} · [{p.Offset},{p.Offset + p.Text.Length})\n{p.Text}";
            Answer.Visibility = Visibility.Visible;
            Answer.ScrollToHome();
            Status.Text = "Exact quote matched. Check the highlighted source for context.";
        }
        catch (Exception)
        {
            if (!operation.IsCancellationRequested)
                Status.Text = "No answer. Local Qwen unavailable, timed out or rejected the text. Search still works.";
        }
        finally
        {
            if (request == operation && !operation.IsCancellationRequested)
            {
                request = null;
                Ask.Content = "_Ask local Qwen";
            }
        }
    }
}
