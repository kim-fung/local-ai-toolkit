using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

public sealed partial class Shell
{
    const string SampleNote = "Garden club, Tuesday. The plant sale is on 14 May at the town hall. Priya will book the tables by Friday. " +
        "We will not sell the old tools. If it rains, the sale moves indoors. Nobody has offered to run the tea stall yet.";
    InstalledModel? chosen;
    // The name LM Studio uses for the chosen model, once it is known.
    string? serverName;
    bool fillingNames;
    // The text the summary on the page is about.
    string summarized = "";
    // Why a question failed, until it is changed or sent again.
    (string Question,string Message)? askProblem;
    readonly List<(string Text,string Reply)> turns = [];
    Func<string,LocalServer> openServer = app => new(app==ModelScan.Ollama ? 11434 : 1234);

    bool Asking => Tab(places[2])==1;
    static bool UsesServer(InstalledModel model) => model.App is ModelScan.Ollama or ModelScan.LmStudio && model.Format=="GGUF";

    void InitTry()
    {
        FindHere.Click += async (_,_) => await FindMyModels();
        Input.TextChanged += (_,_) => ShowTry();
        Question.TextChanged += (_,_) => ShowTry();
        Question.KeyDown += async (_,e) => {
            if (e.Key!=Windows.System.VirtualKey.Enter || !Send.IsEnabled) return;
            e.Handled = true;
            await SendQuestion();
        };
        ServerName.SelectionChanged += (_,_) => { if (!fillingNames && ServerName.SelectedItem is string name) { serverName = name; ShowTry(); } };
        // New answers, and the room for them, arrive at different moments. Both end at the newest one.
        void Newest() => DispatcherQueue.TryEnqueue(()=>TalkScroll.ChangeView(null,TalkScroll.ScrollableHeight,null,true));
        Messages.SizeChanged += (_,_) => Newest();
        TalkScroll.SizeChanged += (_,_) => Newest();
        UseSample.Click += (_,_) => Input.Text = SampleNote;
        Summarize.Click += async (_,_) => await RunSummary();
        Send.Click += async (_,_) => await SendQuestion();
        CopyResult.Click += (_,_) => Copy(ResultText.Text,"Summary");
        UseInApp.Click += async (_,_) => { if (chosen is { } model) await ShowUse(model); };
        ClearTry.Click += async (_,_) => {
            if (await Ask("Clear text and answers?","This clears the text, the summary and the questions on this page. It cannot be undone.","Clear")) ClearTryText();
        };
        ClearTryText();
    }

    void ClearTryText()
    {
        turns.Clear();
        Messages.Children.Clear();
        Input.Text = Question.Text = "";
        ShowNote("\uE8A1","The summary appears here, with the sentences to check.");
        askProblem = null;
        ShowTry();
    }

    string? shownId;
    ScanReport? shownScan;
    void ShowTry()
    {
        var models = Runnable;
        if (chosen==null || !models.Contains(chosen)) chosen = models.FirstOrDefault();
        if (chosen!=null && shownId!=chosen.Id)
        {
            shownId = chosen.Id;
            serverName = null;
            askProblem = null;
            ServerName.Visibility = Visibility.Collapsed;
            // Another model would take over a talk it did not have.
            turns.Clear();
            if (Messages.Children.LastOrDefault() is TextBlock { Tag: "switch" } last) Messages.Children.Remove(last);
            if (Messages.Children.Count>0) Messages.Children.Add(new TextBlock { Text=$"Now asking {NameOf(chosen)}. It does not see the answers above.", Style=Look("Small"), Tag="switch", Margin=new(4,8,0,4) });
        }
        ModelBadge.Content = chosen==null ? Icon("\uE7B8") : Badge(chosen.App);
        ModelName.Text = chosen!=null ? NameOf(chosen) : scan==null ? "No model chosen yet" : "No models that Explorer can run";
        ModelFacts.Text = chosen==null ? scan==null ? "Find the ones on this PC first. It takes a few seconds."
                : scan.Models.Any(m=>ModelGuide.For(m).Status=="starter") && !foundryInstalled ? FoundryMissing : "Get a small one under My models, or save one in Ollama or LM Studio."
            : UsesServer(chosen) ? $"{chosen.App} runs it, so {chosen.App} must be open  \u00B7  {Size(chosen.Bytes)}" : $"Runs with Foundry Local  \u00B7  {Size(chosen.Bytes)}";
        if (chosen==null) ServerName.Visibility = Visibility.Collapsed;
        FindHere.Visibility = models.Length==0 ? Visibility.Visible : Visibility.Collapsed;
        ChooseModel.Visibility = UseInApp.Visibility = models.Length==0 ? Visibility.Collapsed : Visibility.Visible;
        ChooseModel.Content = "Change model";
        if (shownScan!=scan) FillMenu(models);
        foreach (var item in ModelMenu.Items.OfType<RadioMenuFlyoutItem>()) item.IsChecked = ReferenceEquals(item.Tag,chosen);

        bool ready = active==null && chosen!=null;
        int length = Input.Text.Trim().Length;
        Summarize.IsEnabled = ready && length>0;
        Send.IsEnabled = ready && Question.Text.Trim().Length>0;
        UseSample.Visibility = length==0 ? Visibility.Visible : Visibility.Collapsed;
        InputCount.Text = length==0 ? "" : $"{Input.Text.Length:N0} of {FoundryLimits.Characters:N0}";
        InputHint.Text = chosen!=null && UsesServer(chosen) ? $"{chosen.App} is a separate app that can be set to use online models. Check its settings before you use private text."
            : "Your text stays on this PC and is not saved.";
        AskHint.Text = active!=null ? "" : askProblem is { } problem && problem.Question==Question.Text.Trim() ? problem.Message
            : chosen!=null && UsesServer(chosen) ? "Each question stands alone. It can sound sure and still be wrong. " + InputHint.Text
            : "The model also sees up to three earlier questions and answers. Nothing is saved. It can sound sure and still be wrong.";
        if (ResultActions.Visibility==Visibility.Visible) ResultTitle.Text = Input.Text.ReplaceLineEndings("\n").Trim()==summarized ? "Summary" : "Summary of your earlier text";
        AskEmpty.Visibility = Messages.Children.Count==0 ? Visibility.Visible : Visibility.Collapsed;
        ClearTry.Visibility = length>0 || Messages.Children.Count>0 || Question.Text.Length>0 || ResultDone.Visibility==Visibility.Visible ? Visibility.Visible : Visibility.Collapsed;
    }

    void FillMenu(InstalledModel[] models)
    {
        shownScan = scan;
        ModelMenu.Items.Clear();
        foreach (var app in models.GroupBy(m=>m.App))
        {
            if (ModelMenu.Items.Count>0) ModelMenu.Items.Add(new MenuFlyoutSeparator());
            foreach (var model in app.Take(40))
            {
                var item = new RadioMenuFlyoutItem { Text=NameOf(model), KeyboardAcceleratorTextOverride=app.Key, Tag=model, GroupName="Models" };
                item.Click += (_,_) => { chosen = model; ShowTry(); };
                ModelMenu.Items.Add(item);
            }
        }
    }

    void ShowNote(string glyph,string text)
    {
        ResultDone.Visibility = ResultActions.Visibility = Visibility.Collapsed;
        ResultEmpty.Visibility = Visibility.Visible;
        // Hidden text would still be there after clearing.
        ResultText.Text = ResultFacts.Text = summarized = "";
        Checks.Children.Clear();
        ResultIcon.Glyph = glyph;
        ResultNote.Text = text;
    }

    void ShowResult(string title,string text)
    {
        ResultEmpty.Visibility = Checks.Visibility = ResultActions.Visibility = ResultFacts.Visibility = Visibility.Collapsed;
        ResultDone.Visibility = Visibility.Visible;
        ResultTitle.Text = title;
        ResultText.Text = text;
    }

    async Task RunSummary()
    {
        if (active!=null || !Summarize.IsEnabled || chosen is not { } model) return;
        var text = Input.Text.ReplaceLineEndings("\n").Trim();
        string[] parts = [];
        if (!UsesServer(model))
        {
            if (Foundry.Split(text) is not { } split)
            {
                ShowNote("\uE7BA",$"One sentence is longer than {FoundryLimits.PartCharacters} characters. Break it into shorter sentences, then try again.");
                return;
            }
            parts = split;
        }
        ShowNote("\uE916",parts.Length>1 ? $"Starting the model. Your text is in {parts.Length} parts, so this can take a few minutes." : "Starting the model. This can take a minute.");
        var draft = new StringBuilder();
        var clock = System.Diagnostics.Stopwatch.StartNew();
        await Run($"{ModelGuide.Clean(model.Name)} is writing a summary.",$"Summary \u00B7 {ModelGuide.Clean(model.Name)}",async token => {
            var (summary,name) = await Answer(model,text,parts,[],part=>OnPage(token,()=>ShowResult("Draft, not finished",draft.Append(part).ToString())),token);
            return () => {
                ShowResult("Summary",summary);
                if (name!=null) serverName = name;
                summarized = text;
                // This tells the person which of LM Studio's models was asked.
                ResultFacts.Text = $"{ModelGuide.Clean(model.Name)}{(name==null ? "" : $"  \u00B7  LM Studio name: {name}")}  \u00B7  {Seconds(clock.Elapsed)}, with loading";
                ShowChecks(text,summary);
                ResultFacts.Visibility = Checks.Visibility = ResultActions.Visibility = Visibility.Visible;
            };
        },message=>ShowNote("\uE7BA",message));
    }

    // The part of this page that other apps leave to the reader.
    void ShowChecks(string text,string summary)
    {
        Checks.Children.Clear();
        var check = SummaryCheck.Compare(text,summary);
        void Group(string glyph,string look,string title,IReadOnlyList<string> sentences)
        {
            var body = new StackPanel { Spacing=6 };
            body.Children.Add(new TextBlock { Text=title, Style=Look("Strong") });
            foreach (var sentence in sentences) body.Children.Add(Mark(new TextBlock { Style=Look("Text"), IsTextSelectionEnabled=true },sentence));
            var row = new Grid { ColumnSpacing=12 };
            row.ColumnDefinitions.Add(new() { Width=GridLength.Auto });
            row.ColumnDefinitions.Add(new() { Width=new(1,GridUnitType.Star) });
            var icon = Icon(glyph,look);
            (icon.FontSize,icon.VerticalAlignment,icon.Margin) = (16,VerticalAlignment.Top,new(0,2,0,0));
            row.Children.Add(icon);
            Grid.SetColumn(body,1);
            row.Children.Add(body);
            Checks.Children.Add(new Border { Style=Look("Divider"), Margin=new(0,4,0,4) });
            Checks.Children.Add(row);
        }
        if (summary.Length>=text.Length*0.95) Group("\uE7BA","CautionIcon","Not shorter than your text. The model may have copied it, so try another one.",[]);
        if (check.Changed.Count>0) Group("\uE7BA","CautionIcon","May be changed or missing in the summary",check.Changed);
        if (check.New.Count>0) Group("\uE7BA","CautionIcon","Has a number or date your text does not",check.New);
        if (check.Others.Count>0) Group("\uE7B3","QuietIcon","Compare these with the summary too",check.Others);
        if (Checks.Children.Count==0) Group("\uE73E","AccentIcon","No sentences with words like \u201Cnot\u201D or \u201Cif\u201D, and no new numbers or dates",[]);
        Checks.Children.Add(new TextBlock { Text="This only compares words, in English. It misses mistakes such as swapped names.", Style=Look("Small") });
    }

    async Task SendQuestion()
    {
        if (active!=null || !Send.IsEnabled || chosen is not { } model) return;
        var text = Question.Text.ReplaceLineEndings("\n").Trim();
        // Whole earlier turns only. The newest are kept when space is short.
        var history = new List<string>();
        int room = FoundryLimits.Characters-text.Length;
        if (!UsesServer(model)) foreach (var turn in turns.Take(3))
        {
            if ((room-=turn.Text.Length+turn.Reply.Length)<0) break;
            history.InsertRange(0,new[]{turn.Text,turn.Reply});
        }
        var said = Bubble("Bubble","BubbleText",text,"You");
        var reply = Bubble("ReplyBubble","Text","Thinking.","The model");
        Question.Text = "";
        askProblem = null;
        var draft = new StringBuilder();
        var clock = System.Diagnostics.Stopwatch.StartNew();
        await Run($"{ModelGuide.Clean(model.Name)} is answering.",$"Question \u00B7 {ModelGuide.Clean(model.Name)}",async token => {
            void Write(string value) => ((TextBlock)reply.Child).Text = value;
            var (answer,name) = await Answer(model,text,[],[.. history],part=>OnPage(token,()=>Write(draft.Append(part).ToString())),token);
            return () => {
                if (name!=null) serverName = name;
                Write(answer);
                AutomationProperties.SetName(reply,$"The model: {answer}");
                turns.Insert(0,(text,answer));
                if (turns.Count>3) turns.RemoveAt(3);
                Messages.Children.Add(new TextBlock { Text=$"{ModelGuide.Clean(model.Name)}{(name==null ? "" : $"  \u00B7  LM Studio name: {name}")}  \u00B7  {Seconds(clock.Elapsed)}", Style=Look("Small"), Margin=new(4,-4,0,8) });
            };
        },message=>{
            // Give the question back, so it can be sent again.
            Messages.Children.Remove(said);
            Messages.Children.Remove(reply);
            Question.Text = text;
            askProblem = (text,message);
        });
        if (Asking && ReferenceEquals(Nav.SelectedItem,TryItem)) Question.Focus(FocusState.Programmatic);
    }

    Border Bubble(string look,string textLook,string text,string who)
    {
        var bubble = new Border { Style=Look(look), Child=new TextBlock { Text=text, Style=Look(textLook), IsTextSelectionEnabled=true } };
        AutomationProperties.SetName(bubble,$"{who}: {text}");
        Messages.Children.Add(bubble);
        return bubble;
    }

    // Parts are for a summary. Without them, the text is a question. The name is the one LM Studio uses.
    async Task<(string Text,string? Name)> Answer(InstalledModel model,string text,string[] parts,string[] history,Action<string> draft,CancellationToken token)
    {
        if (UsesServer(model)) return await AskServer(model,text,Asking,token);
        var home = scan?.Folders.FirstOrDefault(f=>f.App==model.App && model.Folder.StartsWith(f.Path.TrimEnd('\\')+'\\',StringComparison.OrdinalIgnoreCase))?.Path ?? Foundry.DefaultFolder;
        var request = new FoundryRequest("answer",home) { Model=model.Name, Text=parts.Length>0 ? "" : text, Parts=parts, History=history };
        var reply = await AskFoundry(request,part => { if (part.Draft!=null) draft(part.Draft); },TimeSpan.FromMinutes(parts.Length>0 ? 15 : 5),token);
        return string.IsNullOrWhiteSpace(reply.Text) ? throw FoundryProblem("empty") : (reply.Text.Trim(),null);
    }

    async Task<(string Text,string? Name)> AskServer(InstalledModel model,string text,bool question,CancellationToken token)
    {
        using var server = openServer(model.App);
        string[] offered;
        try { offered = await server.ListAsync(token); }
        catch (Exception ex) when (ex is HttpRequestException or InvalidDataException or IOException or TimeoutException)
        {
            throw new Problem("Failed",model.App==ModelScan.Ollama ? "Ollama did not answer. Open it, then try again."
                : "LM Studio did not answer. Open it, start the local server on its Developer page, then try again.");
        }
        var name = model.App==ModelScan.Ollama ? offered.Contains(model.Name) ? model.Name : null
            : serverName!=null && offered.Contains(serverName) ? serverName : LocalServer.FindName(offered,Path.GetFileName(model.Files[0].Path));
        if (name==null && model.App==ModelScan.Ollama) throw new Problem("Failed","Ollama does not list this model. It may use another folder, or the model was removed.");
        if (name==null)
        {
            var names = LocalServer.ChatNames(offered);
            token.ThrowIfCancellationRequested();
            ShowNames(names);
            throw new Problem("Failed",names.Length==0 ? "LM Studio offers no chat models. Load this one there, then try again." : "Choose the name LM Studio uses for this model at the top, then try again.");
        }
        try
        {
            // The same request as the starter app made by ./lait models use, so both give the same result.
            var reply = LocalServer.WithoutThinking(await server.AskAsync(name,question ? text
                : "Shorten this text. Keep every decision, task, name, date, number, condition and \"not\". " +
                  "If the text says something is unknown, undecided or not done, say so. Leave out small talk. Add nothing. " +
                  "Reply with short sentences only.\nText: " + text,token));
            return reply.Length>0 ? (reply,model.App==ModelScan.Ollama ? null : name) : throw FoundryProblem("empty");
        }
        catch (InvalidDataException ex) { throw new Problem("Failed",$"No complete answer, so it was discarded. {ex.Message}"); }
        catch (Exception ex) when (ex is HttpRequestException or InvalidOperationException or IOException or TimeoutException) { throw new Problem("Failed",$"{model.App} could not answer. {ex.Message}"); }
    }

    void ShowNames(string[] names)
    {
        fillingNames = true;
        ServerName.Items.Clear();
        foreach (var name in names) ServerName.Items.Add(name);
        ServerName.SelectedIndex = -1;
        ServerName.Visibility = names.Length>0 ? Visibility.Visible : Visibility.Collapsed;
        fillingNames = false;
    }
}
