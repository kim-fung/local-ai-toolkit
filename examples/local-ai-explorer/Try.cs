using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Text;
using System.Text.Json;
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
    const string SampleOrder = "Hi, this is Dana Whitfield. I placed order 48213 on 3 March for two desk lamps. It came to 64.50 euros. " +
        "Your site says delivery on 11 March, but I will be away until the 14th.";
    const string SampleFields = "customer, order number, order date, delivery date, total";
    // Two of them have values that are missing, as real ones do.
    const string SampleTable = "text\tcustomer\torder number\tdelivery date\ttotal\n" + SampleOrder + "\tDana Whitfield\t48213\t11 March\t64.50 euros\n" +
        "Please cancel order 51077. It was for Omar Reyes, 120 euros, and has not been sent.\tOmar Reyes\t51077\t-\t120 euros\n" +
        "Order 50931 for Mei Tanaka arrives on 2 June. She has already paid.\tMei Tanaka\t50931\t2 June\t-\n" +
        "Two chairs for Lucas Meyer, 89.90 euros in all. The order number is 49560. No delivery date yet.\tLucas Meyer\t49560\t-\t89.90 euros\n" +
        "Hello, when will my lamp come? I ordered it in May. Thanks, Greta Olsen\tGreta Olsen\t-\t-\t-";
    InstalledModel? chosen;
    // A second model for the same text, or null.
    InstalledModel? other;
    // The names LM Studio uses, by model ID, once they are known.
    readonly Dictionary<string,string> serverNames = [];
    // The model whose name the page asks for.
    InstalledModel? naming;
    bool fillingNames;
    // Why a question failed, until it is changed or sent again.
    (string Question,string Message)? askProblem;
    readonly List<(string Text,string Reply)> turns = [];
    // Ports the person gave, and the app whose port the page asks for.
    readonly Dictionary<string,int> ports = [];
    string? portOf;
    static int UsualPort(string app) => app==ModelScan.Ollama ? 11434 : 1234;
    // What is being typed counts only while the box is there, so a half-typed port is never kept.
    int PortOf(string app) => app==portOf && Port(ServerPort.Text) is { } typed ? typed : ports.GetValueOrDefault(app,UsualPort(app));
    const string PortHint = "Use a number from 1 to 65535.";
    bool PortUsable => portOf==null || Port(ServerPort.Text)!=null;
    static int? Port(string text) => int.TryParse(text,System.Globalization.NumberStyles.None,System.Globalization.CultureInfo.InvariantCulture,out var port) && port is > 0 and < 65536 ? port : null;

    void AskPort(string app)
    {
        var port = PortOf(app);
        KeepPort();
        (ServerPort.Header,ServerPort.Text) = ($"{app} port",port.ToString(System.Globalization.CultureInfo.InvariantCulture));
        portOf = app;
    }

    void KeepPort()
    {
        if (portOf!=null) ports[portOf] = PortOf(portOf);
        portOf = null;
    }

    // To the port box when it has just appeared, because it is above everything else on the page.
    bool FocusPort(string? before)
    {
        if (portOf==null || portOf==before || naming!=null || !ReferenceEquals(Nav.SelectedItem,TryItem) || !ServerPort.Focus(FocusState.Programmatic)) return false;
        ServerPort.SelectAll();
        return true;
    }

    // What the person wrote in place of the summary instruction, or null.
    string? OwnInstruction => PromptView.Visibility==Visibility.Visible && Written(Prompt) is var text && text!=Prompts.Shorten ? text : null;
    static string Written(TextBox box) => box.Text.ReplaceLineEndings("\n").Trim();
    bool Asking => Tab(places[2])==1;
    bool Filling => Tab(places[2])==2;
    // Whether Fill in fields shows the examples instead of one text.
    bool testing;
    bool Testing => Filling && testing;
    // The last examples read, and what is wrong with them.
    (string Text,FieldTable? Table,string Problem) examples = ("",null,"");

    FieldTable? Table()
    {
        if (examples.Text==Examples.Text) return examples.Table;
        examples = (Examples.Text,null,"");
        if (string.IsNullOrWhiteSpace(examples.Text)) return null;
        try { examples.Table = examples.Text.Length<Examples.MaxLength ? FieldTable.Read(examples.Text,FoundryLimits.Characters) : throw new InvalidDataException("That is too much text, so the end was left out. Use fewer or shorter texts."); }
        catch (InvalidDataException ex) { examples.Problem = ex.Message; }
        return examples.Table;
    }

    // The first text as Explorer read it, so a column in the wrong place shows.
    static string FirstRow(FieldTable table)
    {
        var row = table.Rows[0];
        var text = string.Join(' ',row.Text.Split((char[]?)null,StringSplitOptions.RemoveEmptyEntries));
        return $"Row {row.Row}, as Explorer read it: {(text.Length>90 ? text[..90]+"\u2026" : text)}\n"+string.Join('\n',table.Fields.Select((f,i)=>$"{f}: {row.Expected[i] switch { null => "(not checked)", "" => "(should be empty)", var value => value }}"));
    }

    // How long a text can be beside the instruction or the form.
    static int Room(Job job) => FoundryLimits.Characters-(job.Test || !Usable(job) ? 0 : job.Fields!=null ? FieldCheck.Ask(job.Names,"x").Length-1 : job.Instruction!=null ? job.Instruction.Length+Prompts.BeforeText.Length : 0);
    bool tooLong;

    // Another port or LM Studio name can mean another model.
    bool SameServer(SummaryCard card,InstalledModel? model) => model==null || !UsesServer(model) || card.Port==PortOf(model.App) &&
        (model.App==ModelScan.Ollama || card.ServerName==serverNames.GetValueOrDefault(model.Id));

    // With a second model added, the first does not have to do the same again.
    bool OnlySecond(string text,Job job) => chosen!=null && other!=null && First.Has(text,job,chosen.Id) && SameServer(First,chosen) &&
        !(Second.Has(text,job,other.Id) && SameServer(Second,other));

    Job Wanted => Testing ? new(Fields: string.Join(", ",Table()?.Fields ?? []),Test: true) : Filling ? new(Fields: Written(Fields)) : new(OwnInstruction);
    static bool UsesServer(InstalledModel model) => model.App is ModelScan.Ollama or ModelScan.LmStudio && model.Format=="GGUF";

    void InitTry()
    {
        FindHere.Click += async (_,_) => { if (scan!=null && foundryInstalled) Go(ModelsItem,1); else await FindMyModels(); };
        Input.TextChanged += (_,_) => ShowTry();
        Fields.TextChanged += (_,_) => ShowTry();
        Prompt.TextChanged += (_,_) => ShowTry();
        EditPrompt.Click += (_,_) => { PromptView.Visibility = Visibility.Visible; ShowTry(); Prompt.Focus(FocusState.Programmatic); };
        ResetPrompt.Click += (_,_) => { HidePrompt(); ShowTry(); EditPrompt.Focus(FocusState.Programmatic); };
        Examples.TextChanged += (_,_) => ShowTry();
        StartTest.Click += (_,_) => { testing = true; ShowTry(); Examples.Focus(FocusState.Programmatic); };
        EndTest.Click += (_,_) => { testing = false; ShowTry(); StartTest.Focus(FocusState.Programmatic); };
        Question.TextChanged += (_,_) => ShowTry();
        Question.KeyDown += async (_,e) => {
            if (e.Key!=Windows.System.VirtualKey.Enter || !Send.IsEnabled) return;
            e.Handled = true;
            await SendQuestion();
        };
        ServerName.SelectionChanged += (_,_) => { if (!fillingNames && naming!=null && ServerName.SelectedItem is string name) { serverNames[naming.Id] = name; ShowTry(); } };
        ServerPort.TextChanged += (_,_) => {
            bool told = ServerPort.Description!=null;
            // Names from one server say nothing about another.
            if (portOf!=null && PortOf(portOf)!=ports.GetValueOrDefault(portOf,UsualPort(portOf)))
            {
                foreach (var model in Runnable.Where(m=>m.App==portOf)) serverNames.Remove(model.Id);
                if (naming?.App==portOf) naming = null;
            }
            ShowTry();
            if (!told && !PortUsable) Announce(PortHint);
        };
        // New answers, and the room for them, arrive at different moments. Both end at the newest one.
        void Newest() => DispatcherQueue.TryEnqueue(()=>TalkScroll.ChangeView(null,TalkScroll.ScrollableHeight,null,true));
        Messages.SizeChanged += (_,_) => Newest();
        TalkScroll.SizeChanged += (_,_) => Newest();
        UseSample.Click += (_,_) => {
            if (Testing) { Examples.Text = SampleTable; return; }
            if (Filling && Written(Fields).Length==0) Fields.Text = SampleFields;
            Input.Text = Filling ? SampleOrder : SampleNote;
        };
        Summarize.Click += async (_,_) => await RunSummary();
        Send.Click += async (_,_) => await SendQuestion();
        foreach (var card in new[]{First,Second})
        {
            card.CopyResult.Click += (_,_) => Copy(card.ResultText.Text,char.ToUpperInvariant(card.Job.Result[0])+card.Job.Result[1..]);
            card.UseResult.Click += async (_,_) => { if (card.Model is { } model) await ShowUse(model,new(card.Job,card.ServerName,card.Port)); };
            AddHelp(card.Help,()=>card.Model);
        }
        AddHelp(AskHelp,()=>chosen);
        AddOther.Flyout = ChangeOther.Flyout = otherMenu;
        RemoveOther.Click += (_,_) => { other = null; ShowTry(); AddOther.Focus(FocusState.Programmatic); };
        UseInApp.Click += async (_,_) => { if (chosen is { } model) await ShowUse(model,new(Asking ? null : Wanted)); };
        ClearTry.Click += async (_,_) => {
            if (await Ask("Clear text and answers?","This clears your texts, examples, questions and all answers on this page, also under the other tabs. It cannot be undone.","Clear")) ClearTryText();
        };
        ClearTryText();
    }

    static bool Usable(Job job) => job.Fields!=null ? FieldCheck.Accepts(job.Names) : job.Instruction!="";

    void HidePrompt()
    {
        PromptView.Visibility = Visibility.Collapsed;
        Prompt.Text = "";
    }

    void ClearTryText()
    {
        HidePrompt();
        testing = false;
        turns.Clear();
        Messages.Children.Clear();
        Input.Text = Question.Text = Fields.Text = Examples.Text = "";
        examples = ("",null,"");
        First.Empty();
        Second.Empty();
        askProblem = null;
        ShowTry();
    }

    readonly MenuFlyout otherMenu = new() { Placement=Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.BottomEdgeAlignedLeft };
    string? shownId;
    ScanReport? shownScan;
    void ShowTry()
    {
        var models = Runnable;
        if (chosen==null || !models.Contains(chosen)) chosen = models.FirstOrDefault();
        if (chosen!=null && shownId!=chosen.Id)
        {
            shownId = chosen.Id;
            shownScan = null;
            askProblem = null;
            // Another model would take over a talk it did not have.
            turns.Clear();
            if (Messages.Children.LastOrDefault() is TextBlock { Tag: "switch" } last) Messages.Children.Remove(last);
            if (Messages.Children.Count>0) Messages.Children.Add(new TextBlock { Text=$"Now asking {NameOf(chosen)}. It does not see the answers above.", Style=Look("Small"), Tag="switch", Margin=new(4,8,0,4) });
        }
        ModelBadge.Content = chosen==null ? Icon("\uE7B8") : Badge(chosen.App);
        ModelName.Text = chosen!=null ? NameOf(chosen) : scan==null ? "No model chosen yet" : "No models that Explorer can run";
        ModelFacts.Text = chosen==null ? scan==null ? "Find the ones on this PC first. It takes a few seconds."
                : scan.Models.Any(m=>ModelGuide.For(m).Status=="starter") && !foundryInstalled ? FoundryMissing
                : foundryInstalled ? "Get a small one, or save one in Ollama or LM Studio and look again under My models." : "Save a small one in Ollama or LM Studio, then look again."
            : RunsWith(chosen);
        FindHere.Content = scan==null ? "Find my models" : foundryInstalled ? "Get a model" : "Look again";
        FindHere.Visibility = models.Length==0 ? Visibility.Visible : Visibility.Collapsed;
        ChooseModel.Visibility = UseInApp.Visibility = models.Length==0 ? Visibility.Collapsed : Visibility.Visible;
        ChooseModel.Content = "Change model";
        if (shownScan!=scan)
        {
            shownScan = scan;
            FillMenu(ModelMenu,models,model=>{ if (model==other) other = chosen; chosen = model; });
            FillMenu(otherMenu,models.Where(m=>m!=chosen),model=>{ other = model; if (!ChangeOther.Focus(FocusState.Programmatic)) DispatcherQueue.TryEnqueue(()=>ChangeOther.Focus(FocusState.Programmatic)); });
        }
        foreach (var item in ModelMenu.Items.OfType<RadioMenuFlyoutItem>()) item.IsChecked = ReferenceEquals(item.Tag,chosen);
        foreach (var item in otherMenu.Items.OfType<RadioMenuFlyoutItem>()) item.IsChecked = ReferenceEquals(item.Tag,other);

        var (written,job) = (Testing ? string.IsNullOrWhiteSpace(Examples.Text) ? "" : Examples.Text : Written(Input),Wanted);
        bool usable = Usable(job);
        // The box keeps its instruction while another tab is open.
        OwnView.Visibility = Filling ? Visibility.Collapsed : Visibility.Visible;
        EditPrompt.Visibility = Filling || PromptView.Visibility==Visibility.Visible ? Visibility.Collapsed : Visibility.Visible;
        FieldsView.Visibility = StartTest.Visibility = Filling && !testing ? Visibility.Visible : Visibility.Collapsed;
        TestView.Visibility = Testing ? Visibility.Visible : Visibility.Collapsed;
        Input.Visibility = Testing ? Visibility.Collapsed : Visibility.Visible;
        ExamplesRead.Text = Testing && Table() is { } read ? FirstRow(read) : "";
        ExamplesRead.Visibility = ExamplesRead.Text.Length>0 ? Visibility.Visible : Visibility.Collapsed;
        if (Testing) ExamplesHint.Text = Table() is { } table ? $"{(table.Rows.Length==1 ? "1 text" : $"{table.Rows.Length} texts")}. Fields: {string.Join(", ",table.Fields)}. Blank cells are not checked, and - means the field should be empty."
                +(table.Skipped==0 ? "" : table.Skipped==1 ? " 1 text is left out, because it has nothing to check." : $" {table.Skipped} texts are left out, because they have nothing to check.")
            : examples.Problem.Length>0 ? examples.Problem
            : $"First your texts, then a column for each field with the value you expect. The first row has the names. Use - where a text does not say. Blank cells are not checked. Five texts are enough to start, {FieldTable.MaxTexts} is the most.";
        FieldsHint.Text = usable || job.Names.Length==0 ? $"Up to {FieldCheck.MaxFields}, with commas between them." : $"Use up to {FieldCheck.MaxFields} different names of up to 40 characters.";
        if (portOf!=null && portOf!=chosen?.App && (Asking || portOf!=other?.App)) KeepPort();
        ServerPort.Visibility = portOf==null ? Visibility.Collapsed : Visibility.Visible;
        ServerPort.Description = PortUsable ? null : PortHint;
        UseInApp.IsEnabled = active==null && PortUsable && (Asking || usable);
        ShowOther(models,written,job);
        if (naming!=null && naming.Id!=chosen?.Id && naming.Id!=other?.Id) naming = null;
        if (naming==null) { ServerName.Visibility = Visibility.Collapsed; ServerName.Items.Clear(); }

        bool ready = active==null && chosen!=null && PortUsable;
        int length = written.Length;
        int room = Room(job);
        bool over = !Testing && length>room;
        if (over && !tooLong) Announce("Your text is too long.");
        tooLong = over;
        Summarize.IsEnabled = ready && length>0 && usable && !over;
        Send.IsEnabled = ready && Question.Text.Trim().Length>0;
        UseSample.Content = Testing ? "Use a sample" : "Use sample text";
        UseSample.Visibility = length==0 ? Visibility.Visible : Visibility.Collapsed;
        InputCount.Text = length==0 || Testing ? "" : $"{length:N0} of {room:N0}{(!over ? "" : room==FoundryLimits.Characters ? "  \u00B7  Too long" : job.Fields!=null ? "  \u00B7  Too long with these fields" : "  \u00B7  Too long with this instruction")}";
        string Privacy(params InstalledModel?[] used) => string.Join(" and ",used.OfType<InstalledModel>().Where(UsesServer).Select(m=>m.App).Distinct()) is { Length: >0 } apps
            ? $"{apps} can be set to use online models. Check the settings there before you use private text." : "Your text stays on this PC and is not saved.";
        InputHint.Text = Privacy(chosen,other)+(other==null ? "" : " The models run one after the other. One that is already loaded answers faster, so the times are only a guide.");
        AskHint.Text = active!=null ? "" : askProblem is { } problem && problem.Question==Question.Text.Trim() ? problem.Message
            : chosen!=null && UsesServer(chosen) ? "Each question stands alone. It can sound sure and still be wrong. " + Privacy(chosen)
            : "The model also sees up to three earlier questions and answers. Nothing is saved. It can sound sure and still be wrong.";
        AskHelp.Visibility = turns.Count>0 ? Visibility.Visible : Visibility.Collapsed;
        AskEmpty.Visibility = Messages.Children.Count==0 ? Visibility.Visible : Visibility.Collapsed;
        ClearTry.Visibility = length>0 || OwnInstruction is { Length: >0 } || Fields.Text.Length>0 || Input.Text.Length>0 || Examples.Text.Length>0 || Messages.Children.Count>0 || Question.Text.Length>0 || First.ResultDone.Visibility==Visibility.Visible || Second.ResultDone.Visibility==Visibility.Visible ? Visibility.Visible : Visibility.Collapsed;
    }

    // What to try next. General advice only, because nothing here knows why an answer is wrong.
    static void AddHelp(HyperlinkButton link,Func<InstalledModel?> about)
    {
        var panel = new StackPanel { Spacing=8, MaxWidth=320 };
        void Add(string look,string text) => panel.Children.Add(new TextBlock { Text=text, Style=Look(look) });
        var flyout = new Flyout { Content=panel };
        flyout.Opening += (_,_) => {
            panel.Children.Clear();
            Add("Strong","If it is wrong");
            Add("Text","Try shorter text or another model. Larger models are often better, but slower.");
            Add("Strong","If it is slow");
            Add("Text","Try a smaller model, or close other apps to free memory. "+(about() is { } model && UsesServer(model)
                ? "The first answer includes loading the model, so the next one is often faster."
                : "Explorer loads the model again for every answer. Your own app can load it once and keep it ready."));
        };
        link.Click += (_,_) => flyout.ShowAt(link);
        Microsoft.UI.Xaml.Controls.Primitives.FlyoutBase.SetAttachedFlyout(link,flyout);
    }

    static string RunsWith(InstalledModel model)
    {
        var size = Size(model.Bytes).Replace(' ','\u00A0');
        return UsesServer(model) ? $"{model.App} runs it, so {model.App} must be open  \u00B7  {size}" : $"Runs with Foundry Local  \u00B7  {size}";
    }

    void ShowOther(InstalledModel[] models,string text,Job job)
    {
        if (other!=null && (other==chosen || !models.Contains(other))) other = null;
        OtherView.Visibility = models.Length>1 && !Asking ? Visibility.Visible : Visibility.Collapsed;
        AddOther.Visibility = other==null ? Visibility.Visible : Visibility.Collapsed;
        OtherBar.Visibility = Second.Visibility = other==null ? Visibility.Collapsed : Visibility.Visible;
        Summarize.Content = OnlySecond(text,job) ? "Run the second model" : (job.Test ? "Run the test" : job.Fields!=null ? "Fill in" : job.Instruction!=null ? "Run" : "Summarize")+(other==null ? "" : " with both");
        if (other!=null)
        {
            OtherBadge.Content = Badge(other.App);
            OtherName.Text = NameOf(other);
            OtherFacts.Text = RunsWith(other);
            // Side by side, a summary from a model that is no longer chosen would be confusing.
            if (First.Model!=null && First.Model.Id!=chosen?.Id) First.Empty();
        }
        if (Second.Model!=null && Second.Model.Id!=other?.Id) Second.Empty();
        First.Fit(text,job,chosen==null ? "" : NameOf(chosen),SameServer(First,chosen) ? chosen?.Id : null,other!=null);
        Second.Fit(text,job,other==null ? "" : NameOf(other),SameServer(Second,other) ? other?.Id : null,other!=null);
        ArrangeCards();
    }

    void FillMenu(MenuFlyout menu,IEnumerable<InstalledModel> models,Action<InstalledModel> pick)
    {
        menu.Items.Clear();
        foreach (var app in models.GroupBy(m=>m.App))
        {
            if (menu.Items.Count>0) menu.Items.Add(new MenuFlyoutSeparator());
            foreach (var model in app.Take(40))
            {
                var item = new RadioMenuFlyoutItem { Text=NameOf(model), KeyboardAcceleratorTextOverride=app.Key, Tag=model, GroupName=menu==otherMenu ? "Other models" : "Models" };
                item.Click += (_,_) => { pick(model); ShowTry(); };
                menu.Items.Add(item);
            }
        }
    }

    async Task RunSummary()
    {
        if (active!=null || !Summarize.IsEnabled || chosen is not { } model) return;
        var (text,job,second,port,table) = (Testing ? Examples.Text : Written(Input),Wanted,other,portOf,Testing ? Table() : null);
        Task<string?> Start(SummaryCard card,InstalledModel asked,string? taken) => table!=null ? RunTest(card,asked,text,table,job,taken) : RunWith(card,asked,text,job,taken);
        bool onlySecond = OnlySecond(text,job);
        if (second!=null && !onlySecond)
        {
            Second.Model = second;
            Second.Say("\uE916",$"Waiting for {NameOf(model)} to finish.");
        }
        // Below the text, the results can be out of sight.
        if (second!=null || !wideRows) Cards.StartBringIntoView();
        var outcome = onlySecond ? "Completed" : await Start(First,model,null);
        if (second==null || outcome==null) { FocusPort(port); return; }
        // One at a time, because two models may not fit in memory. A failure of the first says nothing about the second.
        if (outcome=="Cancelled") Second.Say("\uE711","Not started.");
        else await Start(Second,second,model.App==second.App ? serverNames.GetValueOrDefault(model.Id) : null);
        FocusPort(port);
    }

    // Returns what happened, or null if the page was cleared or closed. Taken is an LM Studio name that another model on the page has.
    async Task<string?> RunWith(SummaryCard card,InstalledModel model,string text,Job job,string? taken)
    {
        (card.Model,card.ServerName,card.Port) = (model,null,PortOf(model.App));
        string[] parts = [];
        bool shorten = job.Result=="summary";
        var prompt = job.Fields!=null ? FieldCheck.Ask(job.Names,text) : job.Instruction+Prompts.BeforeText+text;
        if (!shorten && prompt.Length>FoundryLimits.Characters)
        {
            card.Say("\uE7BA",$"Your {(job.Fields!=null ? "fields" : "instruction")} and text are longer than {FoundryLimits.Characters:N0} characters together. Use shorter text.");
            return "Failed";
        }
        // Only a summary can be made in parts. Another instruction may need the whole text.
        if (shorten && !UsesServer(model))
        {
            if (Foundry.Split(text) is not { } split)
            {
                card.Say("\uE7BA",$"One sentence is longer than {FoundryLimits.PartCharacters} characters. Break it into shorter sentences, then try again.");
                return "Failed";
            }
            parts = split;
        }
        card.Say("\uE916",parts.Length>1 ? $"Starting the model. Your text is in {parts.Length} parts, so this can take a few minutes." : "Starting the model. This can take a minute.");
        var draft = new StringBuilder();
        var clock = System.Diagnostics.Stopwatch.StartNew();
        return await Run($"{NameOf(model)} is {(shorten ? "writing a summary" : job.Fields!=null ? "filling in the fields" : "answering")}.",$"{(shorten ? "Summary" : job.Fields!=null ? "Fields" : "Own instruction")} \u00B7 {NameOf(model)}",async token => {
            var (summary,name) = await Answer(model,shorten ? text : prompt,shorten,parts,[],part=>OnPage(token,()=>card.Draft(draft.Append(part).ToString())),token,taken);
            IReadOnlyList<FieldValue> fields = [];
            if (job.Fields!=null)
            {
                try { fields = FieldCheck.Read(job.Names,text,summary); }
                catch (InvalidDataException ex) { throw new Problem("Failed",$"{ex.Message.TrimEnd('.')}. Nothing was kept. Try again with another model or other field names."); }
                summary = JsonSerializer.Serialize(fields.ToDictionary(f=>f.Name,f=>f.Value),new JsonSerializerOptions { WriteIndented=true, Encoder=System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping });
            }
            return () => {
                if (name!=null) serverNames[model.Id] = name;
                card.ServerName = name;
                // This tells the person which of LM Studio's models was asked.
                card.Finish(text,job,summary,fields,NameOf(model),$"{(name==null ? "" : $"LM Studio name: {name}  \u00B7  ")}{Seconds(clock.Elapsed)}, with loading");
            };
        },message=>card.Say("\uE7BA",message));
    }

    // One text after the other. Finished ones count even if the rest is cancelled or fails.
    Task<string?> RunTest(SummaryCard card,InstalledModel model,string text,FieldTable table,Job job,string? taken)
    {
        (card.Model,card.ServerName,card.Port) = (model,null,PortOf(model.App));
        var done = new List<TestedText>();
        var clock = System.Diagnostics.Stopwatch.StartNew();
        string? name = null;
        // Called before each text is sent.
        void Use(string next)
        {
            if (name!=null && next!=name) throw new Problem("Failed",$"LM Studio now offers this model as {next}, not {name}, so the rest could be from another model. Run the test again.");
            name = next;
        }
        string Where() => $"Text {done.Count+1} of {table.Rows.Length}";
        void Finish(string? stopped)
        {
            if (name!=null) serverNames[model.Id] = name;
            card.ServerName = name;
            card.FinishTest(text,job,done,NameOf(model),$"{(name==null ? "" : $"LM Studio name: {name}  \u00B7  ")}{done.Count} of {table.Rows.Length} texts  \u00B7  {Seconds(clock.Elapsed)}, with loading",stopped);
        }
        return Run($"{NameOf(model)}: text 1 of {table.Rows.Length}.",$"Test \u00B7 {NameOf(model)}",async token => {
            foreach (var row in table.Rows)
            {
                token.ThrowIfCancellationRequested();
                card.Say("\uE916",$"{Where()}. All of them can take a few minutes.");
                Status.Text = $"{NameOf(model)}: {char.ToLowerInvariant(Where()[0])}{Where()[1..]}.";
                try
                {
                    var (reply,_) = await Answer(model,FieldCheck.Ask(table.Fields,row.Text),false,[],[],_=>{},token,taken,Use);
                    token.ThrowIfCancellationRequested();
                    done.Add(new(row,FieldCheck.Read(table.Fields,row.Text,reply),null));
                }
                catch (Exception ex) when (!token.IsCancellationRequested && (ex is InvalidDataException or Problem { OneText: true })) { done.Add(new(row,[],ex.Message)); }
            }
            return () => Finish(null);
        },message=>{
            if (done.Count==0) card.Say("\uE7BA",message);
            else Finish($"Stopped after {done.Count} of {table.Rows.Length} texts. {message}");
        });
    }

    async Task SendQuestion()
    {
        if (active!=null || !Send.IsEnabled || chosen is not { } model) return;
        var (text,port) = (Question.Text.ReplaceLineEndings("\n").Trim(),portOf);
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
            var (answer,name) = await Answer(model,text,false,[],[.. history],part=>OnPage(token,()=>Write(draft.Append(part).ToString())),token);
            return () => {
                if (name!=null) serverNames[model.Id] = name;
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
        if (!FocusPort(port) && Asking && ReferenceEquals(Nav.SelectedItem,TryItem)) Question.Focus(FocusState.Programmatic);
    }

    Border Bubble(string look,string textLook,string text,string who)
    {
        var bubble = new Border { Style=Look(look), Child=new TextBlock { Text=text, Style=Look(textLook), IsTextSelectionEnabled=true } };
        AutomationProperties.SetName(bubble,$"{who}: {text}");
        Messages.Children.Add(bubble);
        return bubble;
    }

    // Foundry Local gets a summary in parts. Without them, the text is the whole message. The name is the one LM Studio uses.
    async Task<(string Text,string? Name)> Answer(InstalledModel model,string text,bool summary,string[] parts,string[] history,Action<string> draft,CancellationToken token,string? taken=null,Action<string>? use=null)
    {
        if (UsesServer(model)) return await AskServer(model,summary ? Prompts.Summary+text : text,token,taken,use);
        var home = scan?.Folders.FirstOrDefault(f=>f.App==model.App && model.Folder.StartsWith(f.Path.TrimEnd('\\')+'\\',StringComparison.OrdinalIgnoreCase))?.Path ?? Foundry.DefaultFolder;
        var request = new FoundryRequest("answer",home) { Model=model.Name, Text=parts.Length>0 ? "" : text, Parts=parts, History=history };
        var reply = await AskFoundry(request,part => { if (part.Draft!=null) draft(part.Draft); },TimeSpan.FromMinutes(parts.Length>0 ? 15 : 5),token);
        return string.IsNullOrWhiteSpace(reply.Text) ? throw FoundryProblem("empty") : (reply.Text.Trim(),null);
    }

    async Task<(string Text,string? Name)> AskServer(InstalledModel model,string message,CancellationToken token,string? taken,Action<string>? use)
    {
        using var server = new LocalServer(PortOf(model.App));
        string[] offered;
        try { offered = await server.ListAsync(token); }
        catch (Exception ex) when (ex is HttpRequestException or InvalidDataException or IOException or TimeoutException)
        {
            token.ThrowIfCancellationRequested();
            AskPort(model.App);
            // An error is still an answer, often from another app.
            if (ex is InvalidDataException or HttpRequestException { StatusCode: not null })
                throw new Problem("Failed",$"Port {PortOf(model.App)} did not answer the way {model.App} should. {ex.Message} Another app may use that port, or {model.App} may ask for a key, which Explorer cannot send. Check the port at the top, then try again.");
            throw new Problem("Failed",$"{model.App} did not answer on port {PortOf(model.App)}. {(model.App==ModelScan.Ollama ? "Open it" : "Open it and start its server: on the Developer page in LM Studio, or under Settings > Local Model API in Bionic")}. If it uses another port, type that at the top. Then try again.");
        }
        var name = model.App==ModelScan.Ollama ? offered.Contains(model.Name) ? model.Name : null
            : serverNames.TryGetValue(model.Id,out var known) && offered.Contains(known) ? known : LocalServer.FindName(offered,Path.GetFileName(model.Files[0].Path));
        token.ThrowIfCancellationRequested();
        // Without the right name, this may be another app.
        if (name==null) AskPort(model.App);
        else if (portOf==model.App) KeepPort();
        if (name==null && model.App==ModelScan.Ollama) throw new Problem("Failed","Ollama does not list this model. It may use another folder or port, or the model was removed.");
        if (name==null || name==taken)
        {
            var names = LocalServer.ChatNames(offered);
            ShowNames(model,names);
            if (name!=null) throw new Problem("Failed",$"Both models have the LM Studio name {name}, so this would not compare them. Choose the right name for this one at the top, then try again.");
            throw new Problem("Failed",names.Length==0 ? "LM Studio offers no chat models. Load this one there, or check the port at the top, then try again." : "Choose the name LM Studio uses for this model at the top, then try again. If its names are not there, check the port.");
        }
        if (model.App!=ModelScan.Ollama) use?.Invoke(name);
        // A list of names that no longer includes the one in use would only confuse.
        if (naming?.Id==model.Id && !name.Equals(ServerName.SelectedItem)) naming = null;
        try
        {
            var reply = LocalServer.WithoutThinking(await server.AskAsync(name,message,token));
            return reply.Length>0 ? (reply,model.App==ModelScan.Ollama ? null : name) : throw FoundryProblem("empty");
        }
        // "The server used another model" and the like would go wrong for every text.
        catch (InvalidDataException ex) { throw new Problem("Failed",$"No complete answer, so it was discarded. {ex.Message}",!ex.Message.StartsWith("The server")); }
        catch (Exception ex) when (ex is HttpRequestException or InvalidOperationException or IOException or TimeoutException) { throw new Problem("Failed",$"{model.App} could not answer. {ex.Message}"); }
    }

    void ShowNames(InstalledModel model,string[] names)
    {
        naming = names.Length>0 ? model : null;
        ServerName.Header = $"Which LM Studio name is {NameOf(model)}?";
        fillingNames = true;
        ServerName.Items.Clear();
        foreach (var name in names) ServerName.Items.Add(name);
        ServerName.SelectedIndex = -1;
        ServerName.Visibility = names.Length>0 ? Visibility.Visible : Visibility.Collapsed;
        fillingNames = false;
    }
}
