using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media.Imaging;

namespace Desk;

public partial class App : Application
{
    Shell? shell;
    public App()
    {
        InitializeComponent();
        if (Environment.GetCommandLineArgs().Contains("--dark")) RequestedTheme = ApplicationTheme.Dark;
    }
    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        shell = new Shell();
        shell.Activate();
    }
}

public sealed partial class Shell : Window
{
    const string Log = "North ridge field station\nThe ferry departure is at 08:30 from the east dock.\nCollect the weather sensors before noon.";
    const string Ready = "On device   •   Models run only when you choose them.";
    readonly List<string> chat = [];
    readonly Dictionary<string,string> outcomes = new();
    Dictionary<string,string> readiness = new();
    const string Inventory = "Model file check";
    bool inventoryFailed;
    bool discardActivity;
    CancellationTokenSource? active;
    readonly List<Source> sources = [];
    readonly List<string> turns = [];
    string selectedModel = "";
    bool closing, closeAfterCleanup;

    public Shell()
    {
        InitializeComponent();
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppBar);
        AppWindow.SetIcon(Path.Combine(AppContext.BaseDirectory,"app.ico"));
        AppBar.PaneToggleRequested += (_,_) => Nav.IsPaneOpen = !Nav.IsPaneOpen;
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
        AppWindow.Closing += (_,e) => {
            if (active==null) return;
            e.Cancel = true;
            closeAfterCleanup = true;
            Stop();
        };
        Closed += (_,_) => { closing = true; active?.Cancel(); };
        InitNavigation();
        // The viewer centers by desired width, but stretches the frame to MaxWidth.
        // Request the arranged width so short notes cannot shift form inputs.
        void SizeForms() => PageFrame.Width = new[]{2,7,9,10,11,12}.Any(i=>Pages.Children[i].Visibility==Visibility.Visible) && Scroll.ActualWidth>0
            ? Math.Min(Scroll.ActualWidth,PageFrame.MaxWidth) : double.NaN;
        Scroll.SizeChanged += (_,_) => SizeForms();
        void Show(NavigationViewItem item)
        {
            Stop();
            dismissClear?.Invoke();
            var index = item==MyModelsPage ? modelSection : Array.IndexOf(destinations,item);
            ModelTabs.Visibility = item==MyModelsPage ? Visibility.Visible : Visibility.Collapsed;
            if (item==MyModelsPage) ModelTabs.SelectedItem = ModelTabs.Items[Array.IndexOf(ModelSections,index)];
            for (int i=0; i<Pages.Children.Count; i++)
                Pages.Children[i].Visibility = i==index ? Visibility.Visible : Visibility.Collapsed;
            SizeForms();
            PackagedNote.Visibility = Layout.Packaged && index is 1 or 2 or 3 or 4 or 8 ? Visibility.Visible : Visibility.Collapsed;
            Heading.Text = index==0 ? "Try AI on this PC" : item.Content.ToString();
            Scroll.ChangeView(null,0,null,true);
            if (active==null) Status.Text = Manual.IsOn ? "Manual tools only   •   Models disabled in settings." : Ready;
            Refresh();
        }
        Nav.SelectionChanged += (_,e) => Show((NavigationViewItem)e.SelectedItem);
        ModelTabs.SelectionChanged += (_,_) => {
            var index = ModelSections[Math.Max(0,ModelTabs.Items.IndexOf(ModelTabs.SelectedItem))];
            if (index==modelSection) return;
            modelSection = index;
            Show(MyModelsPage);
        };
        Pages.SizeChanged += (_,e) => {
            LayOutTiles(e.NewSize.Width < 460 ? 1 : e.NewSize.Width < 680 ? 2 : 3);
            Chart.Visibility = e.NewSize.Width < 540 ? Visibility.Collapsed : Visibility.Visible;
            StarterChoices.Orientation = e.NewSize.Width < 510 ? Orientation.Vertical : Orientation.Horizontal;
            NextActions.Orientation = e.NewSize.Width < 440 ? Orientation.Vertical : Orientation.Horizontal;
            foreach (var row in new[] {ChatActions,SourceActions,SearchActions,PlanActions,TemplateRow,PictureActions,FoundryActions,MyModelActions})
                row.Orientation = e.NewSize.Width < 360 ? Orientation.Vertical : Orientation.Horizontal;
            Generation.Orientation = Results.Orientation = e.NewSize.Width < 440 ? Orientation.Vertical : Orientation.Horizontal;
            MediumPanel.Width = SmallPanel.Width = e.NewSize.Width < 440 ? double.NaN : (e.NewSize.Width-18)/2;
        };
        InitLab();
        InitFoundry();
        InitStorage();
        InitMachine();
        InitMyModels();
        InitPictures();
        Tile(12,"My models", "Find the models already on this PC and use them in your app.");
        Tile(9,"Foundry Local", "Summarize text or chat with a model saved on this PC.");
        Tile(1,"Chat", "Draft a short reply with Qwen or extract a sentence.");
        Tile(3,"Vision", "Get labels and captions for a drawing or your own picture.");
        Tile(8,"Playground", "Compare Qwen3 and Qwen2.5 on the same prompt.");
        Tile(11,"This PC", "See what your processor, memory and GPU can run.");
        OpenSample.Click += (_,_) => {
            Go(2);
            if (sources.Count==0 && Draft.Text.Length==0 && SourcePath.Text.Length==0) LoadSample();
            else Status.Text = "Your collection and draft are unchanged. Choose Load sample to add the log.";
        };
        Prompt.Text = "Summarize in one sentence: The morning ferry is delayed. The next crossing leaves at noon.";
        Send.Click += async (_,_) => await Respond(true);
        Extract.Click += async (_,_) => await Respond(false);
        BindClear(ClearChat,ChatClearPrompt,KeepChat,ConfirmChat,ClearConversation,Prompt);
        UseContext.Click += (_,_) => ShowContext();
        Prompt.TextChanged += (_,_) => ShowContext();
        Sample.Click += (_,_) => LoadSample();
        Paste.Click += (_,_) => UseText();
        Import.Click += async (_,_) => await ImportFile();
        BindClear(Delete,CollectionClearPrompt,KeepCollection,ConfirmCollection,RemoveSource,Draft);
        Find.Click += async (_,_) => await Search(false);
        Rank.Click += async (_,_) => await Search(true);
        Query.TextChanging += (_,_) => Citations.Text = "";
        Choice.SelectionChanged += (_,_) => Draw();
        Classify.Click += async (_,_) => await Analyze(false);
        Describe.Click += async (_,_) => await Analyze(true);
        Cancel.Click += (_,_) => Stop();
        VerifyFiles.Click += async (_,_) => await CheckModels();
        BindClear(ClearRuns,ClearPrompt,KeepRuns,ConfirmClear,ClearActivity,ManualRoute);
        OperationFilter.SelectionChanged += (_,_) => ShowAttempts();
        AttemptPicker.SelectionChanged += (_,_) => { if (AttemptPicker.SelectedIndex>=0) ShowAttempt(); };
        ManualRoute.Click += (_,_) => OpenManualRoute();
        ReviewFiles.Click += (_,_) => OpenModelsReview();
        ResetPerformance();
        foreach (var option in new[]{Framework,Capability,RuntimeChoice}) option.SelectionChanged += (_,_) => {
            GenerateGuide();
            if (active==null) Status.Text="Selection changed. Clipboard unchanged.";
        };
        GenerateGuide();
        CopyCommand.Click += (_,_) => CopyPreview(commandOnly:true);
        CopyGuide.Click += (_,_) => CopyPreview();
        SaveGuide.Click += (_,_) => Export(GuidePath,Guide.Text,Status);
        SaveReport.Click += (_,_) => Export(ReportPath,Report(),Status);
        BindClear(ClearAll,SessionClearPrompt,KeepSession,ConfirmSession,ClearSession,ClearAll);
        Manual.Toggled += (_,_) => {
            EnableModels();
            ReviewModel();
            ShowFoundry();
            ShowStorage();
            Status.Text = Manual.IsOn ? "Manual tools only. Model buttons disabled." : Ready;
        };
        RemoveSource();
        Draw();
        EnableModels();
        Go(0);
        if (Environment.GetCommandLineArgs().Contains("--smoke"))
        {
            copyText = _ => false;
            // A capture has no window behind it to show through.
            Root.Background = (Microsoft.UI.Xaml.Media.Brush)Application.Current.Resources["SolidBackgroundFillColorBaseBrush"];
            Environment.ExitCode = 1;
            Nav.IsHitTestVisible = false;
            Nav.PreviewKeyDown += (_,e) => e.Handled=true;
            Nav.Loaded += Environment.GetCommandLineArgs().Contains("--shots") ? Shots : Smoke;
        }
    }

    // Same order as the panels in Pages.
    NavigationViewItem[] destinations = [];
    void InitNavigation()
    {
        NavigationViewItem[] named = [Settings,Developer,Lab,FoundryPage,MyModelsPage,MachinePage,MyModelsPage];
        destinations = [.. Nav.MenuItems.OfType<NavigationViewItem>().Except(named),.. named];
        // My models has three panels in Pages. The second one sits between Vision and Performance.
        destinations = [.. destinations[..4],MyModelsPage,.. destinations[4..]];
    }

    // On this PC, Get a model and Explorer tools.
    static readonly int[] ModelSections = [12,10,4];
    int modelSection = 12;
    void Go(int index)
    {
        if (!ModelSections.Contains(index)) { Nav.SelectedItem = destinations[index]; return; }
        if (!ReferenceEquals(Nav.SelectedItem,MyModelsPage)) { modelSection = index; Nav.SelectedItem = MyModelsPage; }
        else ModelTabs.SelectedItem = ModelTabs.Items[Array.IndexOf(ModelSections,index)];
    }

    IconElement IconFor(int index) => destinations[index].Icon is FontIcon font ? new FontIcon { Glyph=font.Glyph, FontSize=20 }
        : new SymbolIcon(((SymbolIcon)destinations[index].Icon).Symbol);

    void Tile(int index, string title, string detail)
    {
        var copy = new StackPanel { Spacing=4 };
        var icon = IconFor(index);
        icon.HorizontalAlignment = HorizontalAlignment.Left;
        icon.Margin = new Thickness(0,0,0,10);
        icon.Foreground = (Microsoft.UI.Xaml.Media.Brush)Application.Current.Resources["AccentTextFillColorPrimaryBrush"];
        copy.Children.Add(icon);
        copy.Children.Add(new TextBlock { Text=title, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap });
        copy.Children.Add(new TextBlock { Text=detail, TextWrapping=TextWrapping.Wrap, Style=(Style)Nav.Resources["Note"] });
        var button = new Button { Content=copy, HorizontalAlignment=HorizontalAlignment.Stretch, VerticalAlignment=VerticalAlignment.Stretch,
            HorizontalContentAlignment=HorizontalAlignment.Stretch, VerticalContentAlignment=VerticalAlignment.Top,
            CornerRadius=new CornerRadius(8), Padding=new Thickness(20,18,20,20) };
        AutomationProperties.SetName(button,$"{title}. {detail}");
        button.Click += (_,_) => OpenRoute(index,"");
        Tiles.Children.Add(button);
    }

    void LayOutTiles(int columns)
    {
        if (Tiles.ColumnDefinitions.Count==columns) return;
        Tiles.ColumnDefinitions.Clear();
        Tiles.RowDefinitions.Clear();
        for (int i=0; i<columns; i++) Tiles.ColumnDefinitions.Add(new() { Width=new GridLength(1,GridUnitType.Star) });
        for (int i=0; i<Tiles.Children.Count; i++)
        {
            if (i%columns==0) Tiles.RowDefinitions.Add(new() { Height=GridLength.Auto });
            Grid.SetColumn((FrameworkElement)Tiles.Children[i],i%columns);
            Grid.SetRow((FrameworkElement)Tiles.Children[i],i/columns);
        }
    }

    void Route(StackPanel host, int index, string title, string detail, string key="")
    {
        var row = new Grid { ColumnSpacing=18 };
        row.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        row.ColumnDefinitions.Add(new() { Width = new GridLength(1,GridUnitType.Star) });
        row.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        row.Children.Add(IconFor(index));
        var copy = new StackPanel { Spacing=3 };
        copy.Children.Add(new TextBlock { Text=title, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap });
        copy.Children.Add(new TextBlock { Text=detail, TextWrapping=TextWrapping.Wrap });
        Grid.SetColumn(copy,1);
        row.Children.Add(copy);
        var arrow = new FontIcon { Glyph="\uE76C", FontSize=14 };
        Grid.SetColumn(arrow,2);
        row.Children.Add(arrow);
        var button = new Button { Content=row, HorizontalAlignment=HorizontalAlignment.Stretch,
            HorizontalContentAlignment=HorizontalAlignment.Stretch, CornerRadius=new CornerRadius(8), Padding=new Thickness(18,14,18,14) };
        AutomationProperties.SetName(button,$"{title}. {detail}");
        button.Click += (_,_) => OpenRoute(index,key);
        host.Children.Add(button);
    }

    bool NeedsFallback(string key) => inventoryFailed || (readiness.TryGetValue(key,out var state) && state!="Files verified");

    void OpenRoute(int index,string key)
    {
        if (active!=null) return;
        if (key.Length==0) { Go(index); return; }
        SelectModel(key);
        if (NeedsFallback(key))
        {
            OpenFallback();
            Status.Text=$"{key}: {readiness.GetValueOrDefault(key,"File check incomplete")}. {Status.Text} Return to Explorer tools in My models (Alt+M) to recheck.";
            return;
        }
        Go(index);
        if (key==Small) TargetModel.SelectedIndex=2;
        var action = key switch { "MiniLM"=>Rank, "Qwen"=>Send, Small=>Compare, "MobileNet"=>Classify, _=>Describe };
        Status.Text = Layout.Packaged ? "This copy cannot run this model. Use the tools without a model, or Foundry Local (Alt+F)."
            : Manual.IsOn ? "Manual tools only. Turn off manual mode in Privacy & settings to run this model."
            : readiness.ContainsKey(key) ? $"{key} selected. Files verified at last check. Choose {action.Content} when ready."
            : $"{key} selected. Files unchecked. Open Explorer tools in My models (Alt+M) to check or choose a manual tool.";
        if (action.IsEnabled) action.Focus(FocusState.Programmatic);
        else if (key!=Small) FocusFallback();
        else LabPrompt.Focus(FocusState.Programmatic);
    }

    void Refresh()
    {
        Latest.Text = history.FirstOrDefault()?.Detail ?? "No runs yet. Try a task to see its elapsed time here.";
        ReviewModel();
        ShowContext();
        Transcript.Text = chat.Count==0 ? "Your last ten exchanges will appear here, newest first." : string.Join("\n\n",chat);
        Models.Children.Clear();
        void Model(int index,string key,string label) => Route(Models,index,
            $"{key}{(selectedModel==key ? " (selected)" : "")}   ·   {readiness.GetValueOrDefault(key,"Unchecked")}   ·   {outcomes.GetValueOrDefault(key,"Not run")}",label,key);
        foreach (var entry in Catalog.Where(x=>Filter.SelectedIndex==0 || Filter.SelectedIndex==x.Category))
            Model(entry.Page,entry.Key,NeedsFallback(entry.Key)
                ? entry.Category switch { 1=>"Open Chat for sentence extraction", 2=>"Open Knowledge for keyword search", _=>"Open Vision for a pixel check" }
                : $"{entry.Description} · {SizeOf(entry.Key)}");
    }

    Task CheckModels()
    {
        if (active!=null || Manual.IsOn || Layout.Packaged) return Task.CompletedTask;
        readiness.Clear();
        sizes.Clear(); PlanText.Text="";
        inventoryFailed=false;
        CheckedAt.Text = "";
        Refresh();
        return Run(Inventory,true,async token => {
            var raw = await Semantic.Run("readiness.ps1","{}",TimeSpan.FromSeconds(60),token);
            return InventoryResult(raw);
        });
    }

    Action InventoryResult(string raw)
    {
        var files = JsonSerializer.Deserialize<Dictionary<string,string>>(raw) ?? throw new InvalidDataException();
        if (files.Count!=Catalog.Length || !files.TryGetValue("Caption",out var caption)) throw new InvalidDataException();
        files[CaptionModel] = caption;
        files.Remove("Caption");
        var measured = new Dictionary<string,long>();
        foreach (var entry in Catalog)
        {
            if (!files.TryGetValue(entry.Key,out var value) || value==null) throw new InvalidDataException();
            if (value is "Missing files" or "Hash mismatch" or "Not local" or "Cannot verify") continue;
            var parts=value.Split('|');
            if (parts.Length!=2 || parts[0]!="Files verified" || !long.TryParse(parts[1],out long bytes) || bytes<=0)
                throw new InvalidDataException();
            measured.Add(entry.Key,bytes);
            files[entry.Key]=parts[0];
        }
        var total=measured.Values.Sum();
        return () => {
            readiness = files;
            sizes = measured;
            CheckedAt.Text = $"Checked at {DateTime.Now:T}   ·   {sizes.Count} of {Catalog.Length} sets verified   ·   {total/1048576d:N1} MiB verified";
        };
    }

    Action? dismissClear;
    void BindClear(Button start, StackPanel question, Button keep, Button confirm, Action clear, Control next)
    {
        AutomationProperties.SetHelpText(keep, ((TextBlock)question.Children[0]).Text);
        void Dismiss()
        {
            question.Visibility = Visibility.Collapsed;
            start.Visibility = Visibility.Visible;
            dismissClear = null;
        }
        start.Click += (_,_) => {
            dismissClear?.Invoke();
            dismissClear = Dismiss;
            start.Visibility = Visibility.Collapsed;
            question.Visibility = Visibility.Visible;
            keep.Focus(FocusState.Programmatic);
        };
        keep.Click += (_,_) => { Dismiss(); start.Focus(FocusState.Programmatic); };
        confirm.Click += (_,_) => {
            if (question.Visibility != Visibility.Visible) return;
            Dismiss();
            clear();
            next.Focus(FocusState.Programmatic);
        };
    }

    void EnableModels() => Compare.IsEnabled = VerifyFiles.IsEnabled = Send.IsEnabled = Rank.IsEnabled = Describe.IsEnabled = Classify.IsEnabled = !Manual.IsOn && !Layout.Packaged;

    void SetBusy(bool running)
    {
        Scroll.IsEnabled = !running;
        Cancel.Visibility = Progress.Visibility = running ? Visibility.Visible : Visibility.Collapsed;
        Progress.IsIndeterminate = running;
        if (running) Cancel.Focus(FocusState.Programmatic);
    }

    void Stop()
    {
        if (active == null) return;
        HidePreview();
        Status.Text = "Stopping local work…";
        active.Cancel();
    }

    // Providers return a UI commit, so cancellation also discards late successes.
    // The result is the recorded outcome, or null when nothing ran or the session was cleared.
    async Task<string?> Run(string name, bool model, Func<CancellationToken,Task<Action>> execute, string? operation=null, string? busy=null)
    {
        if (active != null || (model && Manual.IsOn)) return null;
        bool pinned = Catalog.Any(entry=>entry.Key==name);
        dismissClear?.Invoke();
        if (pinned) SelectModel(name);
        using var request = new CancellationTokenSource();
        active = request;
        discardActivity = false;
        var previous = Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(Nav.XamlRoot) as Control;
        SetBusy(true);
        Status.Text = busy ?? (name==Inventory ? "Verifying local model files…" : model ? $"{name}   •   Checking files and running on CPU…" : $"{name}…");
        var watch = Stopwatch.StartNew();
        string result = "Failed";
        timing = "";
        try
        {
            var render = await execute(request.Token);
            request.Token.ThrowIfCancellationRequested();
            render();
            result = "Completed";
            Status.Text = $"{name}   •   Completed in {watch.Elapsed.TotalMilliseconds:N0} ms";
        }
        catch (ScratchCleanupException)
        {
            // This warning must survive cancellation, navigation and clearing activity.
            closeAfterCleanup = false;
            CleanupWarning.Visibility = Visibility.Visible;
            result = "Cleanup incomplete";
            Status.Text = "Worker cleanup incomplete. Result discarded.";
        }
        catch (Exception) when (request.IsCancellationRequested) { result = "Cancelled"; }
        catch (OperationCanceledException) { result = "Timed out"; Status.Text = $"{name} timed out. Retry or choose a manual tool under Explorer tools in My models (Alt+M)."; }
        catch (Problem problem) { result=problem.Outcome; Status.Text=problem.Message; }
        catch (OutputLimit) { result="Token cap reached"; Status.Text=$"{name}: reply discarded. Raise the cap or ask for a shorter answer."; }
        catch (Exception)
        {
            Status.Text = name==Inventory ? "File check failed. Check PowerShell 7 and the checkout layout, then retry."
                : model ? Explain(name)
                : "Could not import. Use a local, unlinked UTF-8 text file or paste its contents.";
        }
        finally
        {
            active = null;
            if (!closing)
            {
                HidePreview();
                if (!discardActivity)
                {
                    if (result=="Cancelled") Status.Text = $"{name} cancelled. Retry or clear session data in Privacy & settings (Alt+S).";
                    if (name==Inventory)
                    {
                        inventoryFailed=result!="Completed";
                        if (inventoryFailed) CheckedAt.Text=Status.Text;
                    }
                    if (pinned) outcomes[name] = result;
                    RecordAttempt(name,operation ?? name,result,watch.Elapsed.TotalMilliseconds,timing);
                }
                else Status.Text = "Session cleared. No pending work.";
                SetBusy(false);
                Refresh();
                if (!request.IsCancellationRequested) previous?.Focus(FocusState.Programmatic);
                if (closeAfterCleanup) Close();
            }
        }
        return closing || discardActivity ? null : result;
    }

    string timing = "";
    void HidePreview()
    {
        PartialReply.Text = "";
        PartialReply.Visibility = Visibility.Collapsed;
    }
    void ShowPreview(CancellationToken token,string text)
    {
        if (closing || token.IsCancellationRequested || active?.Token!=token) return;
        PartialReply.Text = "Qwen draft   ·   " + text;
        PartialReply.Visibility = Visibility.Visible;
    }
    record Reply(string Text,int Count,double FirstMs,double TotalMs);
    string WithContext(string text, out int count)
    {
        count=0;
        if (UseContext.IsChecked!=true) return text;
        string prefix="";
        foreach (var turn in turns)
        {
            if (turn.Length+prefix.Length+text.Length+6>360 || turn.Length+prefix.Length>200) break;
            prefix=turn+prefix;
            count++;
        }
        return count==0 ? text : prefix+"User: "+text;
    }

    void ShowContext()
    {
        WithContext(Prompt.Text.ReplaceLineEndings("\n").Trim(),out var count);
        ContextInfo.Text = UseContext.IsChecked==true ? $"{count} of 2 prior exchanges fit. Only whole turns are included, up to 200 characters." : "Each message stands alone.";
    }

    Task Respond(bool model)
    {
        string text = Prompt.Text.ReplaceLineEndings("\n").Trim();
        if (text.Length==0 || (model && text.Any(c=>c!='\n' && (c<' ' || c>'~'))))
        {
            Status.Text = "Enter a message. For Qwen use printable ASCII or line breaks.";
            return Task.CompletedTask;
        }
        string name = model ? "Qwen" : "First sentence";
        var input=WithContext(text,out var count);
        return Run(name,model,async token => {
            var timer=Stopwatch.StartNew();
            int end = text.IndexOfAny(['.','?','!']);
            string answer = end<0 ? text : text[..(end+1)];
            string comparison="";
            if (model)
            {
                var baseline=timer.Elapsed.TotalMilliseconds;
                timer.Restart();
                var dispatcher = DispatcherQueue;
                var raw = await Semantic.Run("answer.ps1",JsonSerializer.Serialize(new {input, limit=64, threads=4}),TimeSpan.FromSeconds(120),token,
                    draft => dispatcher.TryEnqueue(()=>ShowPreview(token,draft)));
                var reply = ParseReply(raw,64);
                timing = $"\nFirst sentence {baseline:N3} ms   ·   Qwen {timer.Elapsed.TotalMilliseconds:N0} ms   ·   Prior turns: {count}";
                comparison=$"First sentence    {answer}{timing}\n";
                answer = reply.Text;
                timing += $"\n{reply.Count} tokens   ·   {reply.FirstMs:N0} ms to first token   ·   {reply.TotalMs:N0} ms generation";
            }
            return () => {
                if (model)
                {
                    turns.Insert(0,$"User: {text}\nAssistant: {answer}\n");
                    if (turns.Count>2) turns.RemoveAt(2);
                }
                chat.Insert(0,$"You    {text}\n{comparison}{name}    {answer}");
                if (chat.Count>10) chat.RemoveAt(10);
            };
        }, model ? $"Chat · Qwen3 · Prior turns: {count}" : name);
    }

    bool CanAdd()
    {
        if (sources.Count<4) return true;
        Status.Text="Four sources loaded. Clear the collection before adding more.";
        return false;
    }
    void AddSource(Source value)
    {
        dismissClear?.Invoke();
        sources.Add(value with {Path=$"[{sources.Count+1}] {value.Name}"});
        SourceName.Text = string.Join("\n",sources.Select(s=>$"{s.Name}   ·   {s.Text.Length:N0} characters"));
        Citations.Text = "";
    }
    void LoadSample()
    {
        if (!CanAdd()) return;
        AddSource(new("Field log.txt",Log));
        Query.Text = "departure";
        Status.Text = "Sample loaded. Find keywords or run MiniLM.";
    }
    void UseText()
    {
        if (string.IsNullOrWhiteSpace(Draft.Text)) { Status.Text = "Paste text first."; return; }
        if (!CanAdd()) return;
        AddSource(new("Pasted text",Draft.Text.ReplaceLineEndings("\n")));
        Draft.Text = "";
        Status.Text = "Text loaded for this session.";
    }
    Task ImportFile()
    {
        var path = SourcePath.Text.Trim();
        if (path.Length==0) { Status.Text="Enter a local file path first."; return Task.CompletedTask; }
        if (!CanAdd()) return Task.CompletedTask;
        return Run("File import",false,async token => {
            var file = await Task.Run(()=>Source.Read(path),token);
            return () => { AddSource(file); SourcePath.Text = ""; };
        });
    }
    void RemoveSource()
    {
        sources.Clear();
        SourceName.Text="No sources added yet.";
        SourcePath.Text = Draft.Text = Query.Text = Citations.Text = "";
        Status.Text = "Collection, draft and citations cleared.";
    }
    Task Search(bool model)
    {
        Citations.Text = "";
        var query = Query.Text.Trim();
        if (sources.Count==0 || query.Length==0) { Status.Text = "Load a source and enter a search term."; return Task.CompletedTask; }
        var snapshot=sources.ToArray();
        var passages = model ? snapshot.SelectMany(s=>s.Passages()).Take(129).ToArray() : Array.Empty<Passage>();
        if (model && passages.Length>128) { Status.Text = "More than 128 passages. Use keywords or import a shorter selection."; return Task.CompletedTask; }
        return Run(model ? "MiniLM" : "Keywords",model,async token => {
            static string Quotes(Passage[] matches) => matches.Length==0 ? "No match. Try another word." :
                string.Join("\n\n",matches.Select(p=>$"{p.Citation}\n{p.Text}"));
            var timer=Stopwatch.StartNew();
            var keywords=await Task.Run(()=>LineSearch.Find(snapshot,query),token);
            token.ThrowIfCancellationRequested();
            if (!model) return () => Citations.Text=Quotes(keywords);
            var manualMs=timer.Elapsed.TotalMilliseconds;
            timer.Restart();
            var ranked=await Semantic.Rank(passages,query,token);
            var workerMs=timer.Elapsed.TotalMilliseconds;
            timing=$"\nKeywords {manualMs:N2} ms   ·   MiniLM {workerMs:N0} ms";
            return () => Citations.Text=$"MiniLM   ·   {workerMs:N0} ms\n{Quotes(ranked)}\n\nKeywords   ·   {manualMs:N2} ms\n{Quotes(keywords)}";
        });
    }

    void Draw()
    {
        VisionResult.Text = "";
        int choice = Choice.SelectedIndex;
        if (choice<0) return;
        var timer=Stopwatch.StartNew();
        var rgb = shown = choice==2 && ownPicture!=null ? ownPicture : Drawing.Pixels(choice==0);
        var bitmap = new WriteableBitmap(224,224);
        var bgra = new byte[224*224*4];
        int red = 0;
        for (int i=0,j=0; i<rgb.Length; i+=3,j+=4)
        {
            bgra[j]=rgb[i+2]; bgra[j+1]=rgb[i+1]; bgra[j+2]=rgb[i]; bgra[j+3]=255;
            if (rgb[i]>rgb[i+1]*2 && rgb[i]>rgb[i+2]*2) red++;
        }
        pixelMs=timer.Elapsed.TotalMilliseconds;
        using (var stream = bitmap.PixelBuffer.AsStream()) stream.Write(bgra);
        bitmap.Invalidate();
        Preview.Source = bitmap;
        AutomationProperties.SetName(Preview,choice==2 ? "The middle square of your picture, as the models see it" : choice==0 ? "Drawing of a black and white wall clock showing 3:00" : "Drawing of a red octagonal STOP sign against a blue sky");
        Pixels.Text = $"Pixel check   ·   {red/(224.0*224):P1} predominantly red   ·   {pixelMs:N2} ms without a model";
    }

    double pixelMs;
    byte[] shown = [];

    Task Analyze(bool caption)
    {
        var input = JsonSerializer.Serialize(shown);
        VisionResult.Text = "";
        string name = caption ? CaptionModel : "MobileNet";
        return Run(name,true,async token => {
            var timer=Stopwatch.StartNew();
            var raw = (await Semantic.Run(caption ? "caption.ps1" : "vision.ps1",input,TimeSpan.FromSeconds(60),token)).Trim();
            var output = caption ? JsonSerializer.Deserialize<string>(raw.Split('\n').Last()) : raw;
            if (string.IsNullOrWhiteSpace(output)) throw new InvalidDataException();
            var workerMs=timer.Elapsed.TotalMilliseconds;
            timing=$"\nPixel check {pixelMs:N2} ms   ·   {name} {workerMs:N0} ms";
            return () => VisionResult.Text = $"{name}   ·   {workerMs:N0} ms\n{output}";
        });
    }

    void ClearConversation() { Stop(); HidePreview(); chat.Clear(); turns.Clear(); Prompt.Text = ""; Refresh(); Status.Text = "Conversation cleared."; }
    void ClearActivity()
    {
        history.Clear(); outcomes.Clear(); counts.Clear(); ReportPath.Text="";
        ResetPerformance(); Refresh(); Status.Text = "Activity cleared.";
    }
    void ClearSession()
    {
        dismissClear?.Invoke();
        discardActivity = true;
        selectedModel="";
        StorageModel.SelectedIndex=0;
        UseContext.IsChecked=false;
        ReportPath.Text = GuidePath.Text = "";
        readiness.Clear(); CheckedAt.Text = ""; inventoryFailed=false;
        sizes.Clear(); PlanText.Text=""; LabPrompt.Text=""; ResetLab();
        ClearConversation(); ClearActivity(); RemoveSource(); ForgetPicture();
        ClearFoundryAnswers(); FoundryFolder.Text = Foundry.DefaultFolder; ForgetModels(); FoundryGoal.SelectedIndex=0; ResetMachine(); ResetMyModels();
        Status.Text = "Session data cleared. Your manual mode preference is unchanged.";
    }
}
