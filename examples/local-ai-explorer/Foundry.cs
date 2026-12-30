using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

sealed record SavedModel(string Id,string Folder,long Bytes);

// Finds models by their folders. This process never loads the Foundry Local libraries.
static class Foundry
{
    static string Exe => Path.Combine(AppContext.BaseDirectory,"foundry","FoundryWorker.exe");
    public static bool Installed => File.Exists(Exe);
    public static string DefaultFolder => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".foundry","cache","models");

    public static async Task<FoundryReply> Ask(FoundryRequest request,Action<FoundryReply> progress,TimeSpan timeout,CancellationToken lifetime)
    {
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(lifetime);
        limit.CancelAfter(timeout);
        var token = limit.Token;
        FoundryReply? final = null;
        await Task.Run(()=>WorkerScratch.WithDirectory(async work => {
            Directory.CreateDirectory(work);
            var info = new ProcessStartInfo(Exe) { WorkingDirectory=work };
            info.Environment["EXPLORER_ANSWER_WORK"] = work;
            return await Semantic.Communicate(info,JsonSerializer.Serialize(request),token,async output => {
                long total = 0;
                while (await output.ReadLineAsync(token) is { } line)
                {
                    if ((total+=line.Length)>4_000_000) throw new InvalidDataException("Excessive worker output");
                    // A native library can print too. Only replies are JSON objects.
                    if (!line.StartsWith('{')) continue;
                    if (final!=null) throw new InvalidDataException();
                    var reply = JsonSerializer.Deserialize<FoundryReply>(line) ?? throw new InvalidDataException();
                    if (reply.Done) final = reply; else progress(reply);
                }
                return "";
            });
        }),token).ConfigureAwait(false);
        return final ?? throw new InvalidDataException();
    }

    public static SavedModel[] Find(string folder,CancellationToken token)
    {
        if (!Path.IsPathFullyQualified(folder)) throw new Problem("Failed","Enter the full folder path, for example one that starts with C:\\.");
        if (!Directory.Exists(folder)) return [];
        var found = new List<SavedModel>();
        try { Look(new DirectoryInfo(folder),0); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        { throw new Problem("Failed","Could not read that folder. Check that you can open it, then try again."); }
        return [.. found.OrderBy(m=>m.Id,StringComparer.OrdinalIgnoreCase)];

        void Look(DirectoryInfo at,int depth)
        {
            token.ThrowIfCancellationRequested();
            var name = new FileInfo(Path.Combine(at.FullName,"inference_model.json"));
            if (name.Exists)
            {
                if (ReadId(name) is { } id) found.Add(new(id,at.FullName,at.EnumerateFiles("*",SearchOption.AllDirectories).Sum(f=>f.Length)));
                return;
            }
            // Foundry Local nests publisher, model and version.
            if (depth<3) foreach (var child in at.EnumerateDirectories()) Look(child,depth+1);
        }
    }

    static string? ReadId(FileInfo file)
    {
        try
        {
            if (file.Length>1<<20) return null;
            using var json = JsonDocument.Parse(File.ReadAllBytes(file.FullName));
            var id = json.RootElement.GetProperty("Name").GetString();
            return IsId(id) ? id : null;
        }
        catch (Exception ex) when (ex is JsonException or KeyNotFoundException or InvalidOperationException) { return null; }
    }

    // Whole sentences only. Null when one sentence is too long for a part, because cutting it could lose its meaning.
    public static string[]? Split(string text)
    {
        var parts = new List<string>();
        foreach (var sentence in Sentences(text))
        {
            if (sentence.Length>FoundryLimits.PartCharacters) return null;
            if (parts.Count>0 && parts[^1].Length+1+sentence.Length<=FoundryLimits.PartCharacters) parts[^1] += " "+sentence;
            else parts.Add(sentence);
        }
        return [.. parts];
    }

    // Small models can turn "do not" into "do", so these sentences are shown word for word.
    public static string[] ToCheck(string text) => [.. Sentences(text).Where(s=>Regex.IsMatch(s,
        @"\b(not|no|never|none|nobody|nothing|neither|nor|without|cannot|if|unless|until|except|only|otherwise|instead)\b|n['\u2019]t\b",RegexOptions.IgnoreCase))];

    static readonly HashSet<string> Common = [.. ("a an and any are as at be been by can could did do does for from had has have he her his i in is it its me my of on or our " +
        "she should so that the their there they this to us was we were what when where which who will with would you your").Split(' ')];

    // Sentences to check that no summary line seems to carry with its condition or negative. A word comparison, so it can miss mistakes.
    public static string[] Changed(string text,string summary)
    {
        const string condition = @"\b(if|unless|until|except|only|otherwise|instead)\b", negative = @"\b(not|no|never|none|nobody|nothing|neither|nor|without|cannot|un\w+ed|reject\w*|refus\w*|declin\w*)\b|n['\u2019]t\b";
        var lines = Sentences(summary).Select(s=>(Text:s,Words:Content(s))).ToArray();
        return [.. ToCheck(text).Where(sentence => {
            var words = Content(sentence);
            return words.Count==0 || !lines.Any(l=>l.Words.Count(words.Contains)*2>=words.Count && Kept(condition,l.Text) && Kept(negative,l.Text));
            bool Kept(string pattern,string line) => !Regex.IsMatch(sentence,pattern,RegexOptions.IgnoreCase) || Regex.IsMatch(line,pattern,RegexOptions.IgnoreCase);
        })];

        static HashSet<string> Content(string s) => [.. Regex.Matches(s.ToLowerInvariant(),@"[\p{L}\p{N}]+").Select(m=>m.Value.Length>3 && m.Value.EndsWith('s') ? m.Value[..^1] : m.Value)
            .Where(w=>w.Length>1 && !Common.Contains(w) && !Regex.IsMatch(w,$"{condition}|{negative}"))];
    }

    static IEnumerable<string> Sentences(string text) => Regex.Split(text,@"(?<=[.!?])\s+|\s*\n\s*").Select(s=>s.Trim()).Where(s=>s.Length>0);

    public static bool IsId(string? id) => id is { Length: <=120 } && Regex.IsMatch(id,@"^[A-Za-z0-9._-]+(:\d+)?\z");
}

public sealed partial class Shell
{
    const string FoundryTask = "Foundry Local";
    const string FoundrySampleText = "Mira chose tulips for the April stall. We will not order roses. The delivery date is still open; Tom will ask the grower on Friday.";
    const string FoundryMissing = "This copy of Explorer was built without Foundry Local. See the README to add it.";
    Func<FoundryRequest,Action<FoundryReply>,TimeSpan,CancellationToken,Task<FoundryReply>> askFoundry = Foundry.Ask;
    bool foundryInstalled = Foundry.Installed;
    bool listed;
    SavedModel[] savedModels = [];
    readonly List<(string Text,string Reply)> foundryTurns = [];
    readonly List<string> foundryLog = [];

    bool Summarizing => FoundryGoal.SelectedIndex==0;

    void InitFoundry()
    {
        FoundryDraft.RegisterPropertyChangedCallback(TextBlock.TextProperty,(_,_) => FoundryDraft.Visibility = FoundryDraft.Text.Length>0 ? Visibility.Visible : Visibility.Collapsed);
        FoundryFolder.Text = Foundry.DefaultFolder;
        FoundryFolder.TextChanged += (_,_) => ForgetModels();
        FindModels.Click += async (_,_) => await ListSaved();
        FoundryGoal.SelectionChanged += (_,_) => ShowFoundry();
        FoundryText.TextChanged += (_,_) => ShowFoundry();
        FoundrySample.Click += (_,_) => {
            if (FoundryText.Text.Trim().Length>0 && FoundryText.Text!=FoundrySampleText) { Status.Text = "Your text is unchanged. Clear the box to use the sample."; return; }
            FoundryText.Text = FoundrySampleText;
            Status.Text = "Sample text added.";
        };
        FoundryRun.Click += async (_,_) => await RunFoundry();
        BindClear(ClearFoundry,FoundryClearPrompt,KeepFoundry,ConfirmFoundry,ClearFoundryAnswers,FoundryText);
        ForgetModels();
        ClearFoundryAnswers();
    }

    void ForgetModels(bool keepDetails=false)
    {
        listed = false;
        savedModels = [];
        if (!keepDetails) catalogEntries = [];
        FoundryModel.Items.Clear();
        FoundryState.Text = "Not looked yet. Choose Find my models.";
        ShowFoundry();
        ShowStorage();
    }

    void ClearFoundryAnswers()
    {
        foundryTurns.Clear(); foundryLog.Clear();
        FoundryText.Text = "";
        FoundryDraft.Text = "";
        FoundryAnswer.Text = "Answers appear here, newest first.";
        ShowFoundry();
        Status.Text = "Answers and text cleared.";
    }

    void ShowFoundry()
    {
        FoundryRun.Content = Summarizing ? "Summarize" : "Send message";
        FoundryText.Header = Summarizing ? "Text to summarize" : "Message";
        FoundryModel.IsEnabled = FoundryModel.Items.Count>0;
        FoundryRun.IsEnabled = foundryInstalled && !Manual.IsOn && FoundryModel.Items.Count>0 && FoundryText.Text.Trim().Length>0;
        ClearFoundry.IsEnabled = foundryLog.Count>0 || FoundryText.Text.Length>0;
        FoundryHint.Text = !foundryInstalled ? FoundryMissing
            : Manual.IsOn ? "Manual tools only. Turn that off in Privacy & settings to use a model."
            : FoundryModel.Items.Count==0 ? "Find your models first."
            : FoundryText.Text.Trim().Length==0 ? "Add some text to continue."
            : Summarizing ? $"{FoundryText.Text.Length:N0} of {FoundryLimits.Characters:N0} characters. Longer text is summarized in small parts."
            : "The model also sees up to three earlier messages and answers from this page.";
    }

    async Task ListSaved()
    {
        if (active!=null) return;
        var folder = FoundryFolder.Text.Trim();
        var chosen = FoundryModel.SelectedItem as string;
        ForgetModels(keepDetails:true);
        FoundryState.Text = StorageState.Text = "Looking.";
        var outcome = await Run("Model list",false,async token => {
            var models = await Task.Run(()=>Foundry.Find(folder,token),token);
            return () => {
                savedModels = models;
                listed = true;
                foreach (var model in models) FoundryModel.Items.Add(model.Id);
                FoundryModel.SelectedIndex = models.Length==0 ? -1 : Math.Max(0,FoundryModel.Items.IndexOf(chosen));
                FoundryState.Text = models.Length switch {
                    0 => "No Foundry Local models in this folder. Check the folder, or get one on the Model storage page (Alt+L).",
                    1 => "Found 1 model.",
                    _ => $"Found {models.Length} models."
                };
            };
        });
        if (outcome!="Completed" && outcome!=null) FoundryState.Text = Status.Text;
        ShowFoundry();
        ShowStorage(outcome=="Completed" || outcome==null ? null : Status.Text);
    }

    async Task RunFoundry()
    {
        if (active!=null || !FoundryRun.IsEnabled || FoundryModel.SelectedItem is not string model) return;
        var text = FoundryText.Text.ReplaceLineEndings("\n").Trim();
        var summarize = Summarizing;
        string[] parts = [];
        if (summarize)
        {
            if (Foundry.Split(text) is not { } split)
            {
                FoundryDraft.Text = Status.Text = $"One sentence is longer than {FoundryLimits.PartCharacters} characters. Break it into shorter sentences, then try again.";
                return;
            }
            parts = split;
        }
        // Whole earlier turns only, newest kept first when space is short.
        var history = new List<string>();
        int room = FoundryLimits.Characters-text.Length;
        if (!summarize) foreach (var turn in foundryTurns.Take(3))
        {
            if ((room-=turn.Text.Length+turn.Reply.Length)<0) break;
            history.InsertRange(0,new[]{turn.Text,turn.Reply});
        }
        var request = new FoundryRequest("answer",FoundryFolder.Text.Trim()) { Model=model, Text=summarize ? "" : text, Parts=parts, History=[.. history] };
        var draft = new StringBuilder();
        FoundryDraft.Text = parts.Length>1 ? $"Starting the model. Your text is in {parts.Length} parts, so this can take a few minutes." : "Starting the model. This can take a minute.";
        FoundryAnswers.StartBringIntoView(new() { VerticalAlignmentRatio=0 });
        var outcome = await Run(FoundryTask,true,async token => {
            var clock = Stopwatch.StartNew();
            var reply = await AskFoundry(request,part => {
                if (part.Draft!=null) OnPage(token,()=>FoundryDraft.Text = "Draft, not finished:\n"+draft.Append(part.Draft));
            },TimeSpan.FromMinutes(summarize ? 15 : 5),token);
            if (string.IsNullOrWhiteSpace(reply.Text)) throw FoundryProblem("empty");
            var seconds = clock.Elapsed.TotalSeconds;
            return () => {
                if (!summarize)
                {
                    foundryTurns.Insert(0,(text,reply.Text));
                    if (foundryTurns.Count>3) foundryTurns.RemoveAt(3);
                }
                foundryLog.Insert(0,$"{(summarize ? "Summary" : $"You: {text}\n\nAnswer")} from {model} in {seconds:N0} s\n{reply.Text}{(summarize ? Reminder(text,reply.Text) : "")}");
                if (foundryLog.Count>10) foundryLog.RemoveAt(10);
                FoundryAnswer.Text = string.Join("\n\n",foundryLog);
                if (!summarize) FoundryText.Text = "";
            };
        },$"{FoundryTask} · {model} · {(summarize ? "Summary" : $"Message · Earlier turns: {history.Count/2}")}","Working on this PC. You can cancel at any time.");
        FoundryAnswers.StartBringIntoView(new() { VerticalAlignmentRatio=0 });
        FoundryDraft.Text = outcome switch { null or "Completed" => "", "Cancelled" => "Cancelled. The unfinished answer was discarded and your text is still here.", _ => Status.Text };
        ShowFoundry();
    }

    static string Reminder(string text,string summary)
    {
        var all = Foundry.ToCheck(text);
        if (all.Length==0) return "\n\nNo sentences with words like \u201Cnot\u201D or \u201Cif\u201D were found. Still check names and dates.";
        var changed = Foundry.Changed(text,summary);
        return List("These may be changed or missing in the summary:",changed)+List("Also check the summary against these sentences from your text:",[.. all.Except(changed)]);
        static string List(string title,string[] lines) => lines.Length==0 ? "" : $"\n\n{title}\n"+string.Join("\n",lines.Select(l=>$"\u2022 {l}"));
    }

    // Late worker output must not reach a page after cancelling, leaving or closing.
    void OnPage(CancellationToken token,Action change) => DispatcherQueue.TryEnqueue(()=>{
        if (!closing && !token.IsCancellationRequested && active?.Token==token) change();
    });

    async Task<FoundryReply> AskFoundry(FoundryRequest request,Action<FoundryReply> progress,TimeSpan timeout,CancellationToken token)
    {
        if (!foundryInstalled) throw new Problem("Failed",FoundryMissing);
        FoundryReply reply;
        try { reply = await askFoundry(request,progress,timeout,token); }
        catch (OperationCanceledException) when (!token.IsCancellationRequested)
        { throw new Problem("Timed out",$"Stopped after {timeout.TotalMinutes:N0} minutes without finishing. Try again, or use shorter text or a smaller model."); }
        catch (Exception ex) when (ex is not (OperationCanceledException or ScratchCleanupException)) { throw FoundryProblem("stopped"); }
        return reply.Error==null ? reply : throw FoundryProblem(reply.Error);
    }

    static Problem FoundryProblem(string code) => code switch {
        "cut-off" => new("Token cap reached","The model ran out of room before finishing, so its answer was discarded. Try shorter text or another model."),
        "empty" => new("Failed","The model finished without an answer. Try different text or another model."),
        "too-long" => new("Failed","That is too long for this model. Shorten the text and try again."),
        "not-saved" => new("Failed","That model is not fully saved on this PC. Get it again on the Model storage page (Alt+L)."),
        "unknown" => new("Failed","Foundry Local does not list that model. It may be too old, or this PC may be offline. Try another model."),
        "changed" => new("Failed","The size or license no longer matches what you approved. Nothing was downloaded. Look up the details again."),
        "stopped" => new("Failed","Foundry Local stopped unexpectedly. Close other apps to free memory, or try a smaller model."),
        _ => new("Failed","Foundry Local could not finish. Check free memory and disk space, then try again.")
    };
}
