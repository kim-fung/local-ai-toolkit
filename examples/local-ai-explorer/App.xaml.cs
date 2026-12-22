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
    public App() => InitializeComponent();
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
    readonly List<string> history = [], chat = [];
    readonly Dictionary<string,string> outcomes = new();
    Dictionary<string,string> readiness = new();
    const string Inventory = "Model file check";
    bool discardActivity;
    CancellationTokenSource? active;
    Source? source;
    bool closing, closeAfterCleanup;

    public Shell()
    {
        InitializeComponent();
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
        AppWindow.Closing += (_,e) => {
            if (active==null) return;
            e.Cancel = true;
            closeAfterCleanup = true;
            Stop();
        };
        Closed += (_,_) => { closing = true; active?.Cancel(); };
        Nav.SelectionChanged += (_,e) => {
            Stop();
            var item = (NavigationViewItem)e.SelectedItem;
            var index = item == Settings ? 6 : item == Developer ? 7 : Nav.MenuItems.OfType<NavigationViewItem>().ToList().IndexOf(item);
            for (int i=0; i<Pages.Children.Count; i++)
                Pages.Children[i].Visibility = i==index ? Visibility.Visible : Visibility.Collapsed;
            Heading.Text = index==0 ? Title : item.Content.ToString();
            Scroll.ChangeView(null,0,null,true);
            if (active==null) Status.Text = Manual.IsOn ? "Manual tools only   •   Models disabled in settings." : Ready;
            Refresh();
        };
        Pages.SizeChanged += (_,e) => {
            Chart.Visibility = e.NewSize.Width < 540 ? Visibility.Collapsed : Visibility.Visible;
            StarterChoices.Orientation = e.NewSize.Width < 470 ? Orientation.Vertical : Orientation.Horizontal;
            foreach (var row in new[] {ChatActions,SourceActions,SearchActions})
                row.Orientation = e.NewSize.Width < 360 ? Orientation.Vertical : Orientation.Horizontal;
        };
        Route(Routes,1,"Chat", "Draft a short reply with Qwen or extract a sentence.");
        Route(Routes,3,"Vision", "Compare labels and captions for a synthetic drawing.");
        OpenSample.Click += (_,_) => {
            Go(2);
            if (source==null && Draft.Text.Length==0) LoadSample();
            else Status.Text = "Your source and draft are unchanged. Choose Load sample to replace them.";
        };
        Prompt.Text = "Summarize in one sentence: The morning ferry is delayed. The next crossing leaves at noon.";
        Send.Click += async (_,_) => await Respond(true);
        Extract.Click += async (_,_) => await Respond(false);
        ClearChat.Click += (_,_) => ClearConversation();
        Sample.Click += (_,_) => LoadSample();
        Paste.Click += (_,_) => UseText();
        Import.Click += async (_,_) => await ImportFile();
        Delete.Click += (_,_) => RemoveSource();
        Find.Click += async (_,_) => await Search(false);
        Rank.Click += async (_,_) => await Search(true);
        Query.TextChanging += (_,_) => Citations.Text = "";
        Choice.SelectionChanged += (_,_) => Draw();
        Classify.Click += async (_,_) => await Analyze(false);
        Describe.Click += async (_,_) => await Analyze(true);
        Cancel.Click += (_,_) => Stop();
        StopAndClear.Click += (_,_) => ClearSession();
        VerifyFiles.Click += async (_,_) => await CheckModels();
        ClearRuns.Click += (_,_) => ClearActivity();
        foreach (var option in new[]{Framework,Capability,RuntimeChoice}) option.SelectionChanged += (_,_) => GenerateGuide();
        GenerateGuide();
        SaveGuide.Click += (_,_) => Export(GuidePath,Guide.Text,Status);
        SaveReport.Click += (_,_) => Export(ReportPath,Metrics.Text,Status);
        ClearAll.Click += (_,_) => ClearSession();
        Manual.Toggled += (_,_) => {
            EnableModels();
            Status.Text = Manual.IsOn ? "Manual tools only. Model buttons disabled." : Ready;
        };
        RemoveSource();
        Draw();
        Go(0);
        if (Environment.GetCommandLineArgs().Contains("--smoke"))
        {
            Environment.ExitCode = 1;
            Nav.IsHitTestVisible = false;
            Nav.PreviewKeyDown += (_,e) => e.Handled=true;
            Nav.Loaded += Smoke;
        }
    }

    void Go(int index) => Nav.SelectedItem = index==6 ? Settings : index==7 ? Developer : Nav.MenuItems.OfType<NavigationViewItem>().ElementAt(index);

    void Route(StackPanel host, int index, string title, string detail)
    {
        var item = (NavigationViewItem)Nav.MenuItems[index];
        var row = new Grid { ColumnSpacing=18 };
        row.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        row.ColumnDefinitions.Add(new() { Width = new GridLength(1,GridUnitType.Star) });
        row.ColumnDefinitions.Add(new() { Width = GridLength.Auto });
        row.Children.Add(new SymbolIcon(((SymbolIcon)item.Icon).Symbol));
        var copy = new StackPanel { Spacing=3 };
        copy.Children.Add(new TextBlock { Text=title, FontSize=16, FontWeight=Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping=TextWrapping.Wrap });
        copy.Children.Add(new TextBlock { Text=detail, TextWrapping=TextWrapping.Wrap });
        Grid.SetColumn(copy,1);
        row.Children.Add(copy);
        var arrow = new FontIcon { Glyph="\uE76C", FontSize=14 };
        Grid.SetColumn(arrow,2);
        row.Children.Add(arrow);
        var button = new Button { Content=row, HorizontalAlignment=HorizontalAlignment.Stretch,
            HorizontalContentAlignment=HorizontalAlignment.Stretch, Padding=new Thickness(18,14,18,14) };
        AutomationProperties.SetName(button,$"{title}. {detail}");
        button.Click += (_,_) => Go(index);
        host.Children.Add(button);
    }

    void Refresh()
    {
        Latest.Text = history.FirstOrDefault() ?? "No runs yet. Try a task to see its elapsed time here.";
        Metrics.Text = history.Count==0 ? Latest.Text : string.Join("\n\n",history);
        SaveReport.IsEnabled = history.Count>0;
        Transcript.Text = chat.Count==0 ? "Your last ten exchanges will appear here, newest first." : string.Join("\n\n",chat);
        Models.Children.Clear();
        void Model(int index,string key,string label) => Route(Models,index,
            $"{key}   ·   {readiness.GetValueOrDefault(key,"Unchecked")}   ·   {outcomes.GetValueOrDefault(key,"Not run")}",label);
        Model(1,"Qwen","Qwen3 1.7B • Short text generation • Foundry cache");
        Model(2,"MiniLM","Sentence embeddings • Local evaluation folder");
        Model(3,"MobileNet","MobileNetV2 • ImageNet classification • Local evaluation folder");
        Model(3,"ViT–GPT-2","Caption generation • Local caption assets");
    }

    Task CheckModels()
    {
        readiness.Clear();
        CheckedAt.Text = "";
        Refresh();
        return Run(Inventory,true,async token => {
            var raw = await Semantic.Run("readiness.ps1","{}",TimeSpan.FromSeconds(60),token);
            var files = JsonSerializer.Deserialize<Dictionary<string,string>>(raw) ?? throw new InvalidDataException();
            files["ViT–GPT-2"] = files["Caption"];
            files.Remove("Caption");
            if (files.Count!=4 || !new[]{"Qwen","MiniLM","MobileNet","ViT–GPT-2"}.All(files.ContainsKey)) throw new InvalidDataException();
            return () => {
                readiness = files;
                CheckedAt.Text = $"Checked at {DateTime.Now:T}   ·   {files.Values.Count(v=>v=="Files verified")} of 4 sets verified";
            };
        });
    }

    void EnableModels() => VerifyFiles.IsEnabled = Send.IsEnabled = Rank.IsEnabled = Describe.IsEnabled = Classify.IsEnabled = !Manual.IsOn;

    void SetBusy(bool running)
    {
        Scroll.IsEnabled = !running;
        StopAndClear.Visibility = Cancel.Visibility = Progress.Visibility = running ? Visibility.Visible : Visibility.Collapsed;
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
    async Task Run(string name, bool model, Func<CancellationToken,Task<Action>> execute)
    {
        if (active != null || (model && Manual.IsOn)) return;
        using var request = new CancellationTokenSource();
        active = request;
        discardActivity = false;
        var previous = Microsoft.UI.Xaml.Input.FocusManager.GetFocusedElement(Nav.XamlRoot) as Control;
        SetBusy(true);
        Status.Text = name==Inventory ? "Verifying local model files…" : model ? $"{name}   •   Checking files and running on CPU…" : $"{name}…";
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
        catch (OperationCanceledException) { result = "Timed out"; Status.Text = $"{name} timed out. Retry or use manual tools."; }
        catch (Exception)
        {
            Status.Text = name==Inventory ? "File check failed. Check PowerShell 7 and the checkout layout, then retry."
                : model ? $"{name} could not finish. Try a shorter input or check Models for local requirements."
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
                    if (result=="Cancelled") Status.Text = $"{name} cancelled. You can retry.";
                    if (model && name!=Inventory) outcomes[name] = result;
                    history.Insert(0,$"{DateTime.Now:HH:mm:ss}    {name}    ·    {result}    ·    {watch.Elapsed.TotalMilliseconds:N0} ms{timing}");
                    if (history.Count>20) history.RemoveAt(20);
                }
                else Status.Text = "Session cleared. No pending work.";
                SetBusy(false);
                Refresh();
                if (!request.IsCancellationRequested) previous?.Focus(FocusState.Programmatic);
                if (closeAfterCleanup) Close();
            }
        }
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
    Task Respond(bool model)
    {
        string text = Prompt.Text.ReplaceLineEndings("\n").Trim();
        if (text.Length==0 || (model && text.Any(c=>c!='\n' && (c<' ' || c>'~'))))
        {
            Status.Text = "Enter a message. For Qwen use printable ASCII or line breaks.";
            return Task.CompletedTask;
        }
        string name = model ? "Qwen" : "First sentence";
        return Run(name,model,async token => {
            int end = text.IndexOfAny(['.','?','!']);
            string answer = end<0 ? text : text[..(end+1)];
            if (model)
            {
                var dispatcher = DispatcherQueue;
                var raw = await Semantic.Run("answer.ps1",JsonSerializer.Serialize(text),TimeSpan.FromSeconds(120),token,
                    draft => dispatcher.TryEnqueue(()=>ShowPreview(token,draft)));
                var reply = JsonSerializer.Deserialize<Reply>(raw) ?? throw new InvalidDataException();
                if (string.IsNullOrWhiteSpace(reply.Text)) throw new InvalidDataException();
                answer = reply.Text;
                timing = $"\n{reply.Count} tokens   ·   {reply.FirstMs:N0} ms to first token   ·   {reply.TotalMs:N0} ms generation";
            }
            return () => {
                chat.Insert(0,$"You    {text}\n{name}    {answer}");
                if (chat.Count>10) chat.RemoveAt(10);
            };
        });
    }

    void SetSource(Source? value)
    {
        source = value;
        SourceName.Text = source==null ? "No source selected" : $"{source.Name}   ·   {source.Text.Length:N0} characters";
        Draft.Text = Query.Text = Citations.Text = "";
    }
    void LoadSample()
    {
        SetSource(new("Field log.txt",Log));
        Draft.Text = Log;
        Query.Text = "departure";
        Status.Text = "Sample loaded. Find keywords or run MiniLM.";
    }
    void UseText()
    {
        if (string.IsNullOrWhiteSpace(Draft.Text)) { Status.Text = "Paste text first."; return; }
        SetSource(new("Pasted text",Draft.Text.ReplaceLineEndings("\n")));
        Status.Text = "Text loaded for this session.";
    }
    Task ImportFile()
    {
        var path = Draft.Text.Trim();
        return Run("File import",false,async token => {
            var file = await Task.Run(()=>Source.Read(path),token);
            return () => SetSource(file);
        });
    }
    void RemoveSource() { SetSource(null); Status.Text = "Session copy, draft and citations cleared."; }
    Task Search(bool model)
    {
        Citations.Text = "";
        var query = Query.Text.Trim();
        if (source==null || query.Length==0) { Status.Text = "Load a source and enter a search term."; return Task.CompletedTask; }
        var passages = model ? source.Passages().Take(129).ToArray() : Array.Empty<Passage>();
        if (model && passages.Length>128) { Status.Text = "More than 128 passages. Use keywords or import a shorter selection."; return Task.CompletedTask; }
        return Run(model ? "MiniLM" : "Keywords",model,async token => {
            var matches = model ? await Semantic.Rank(passages,query,token) : LineSearch.Find(source,query);
            return () => Citations.Text = matches.Length==0 ? "No match. Try another word." :
                string.Join("\n\n",matches.Select(p=>$"{p.Citation}\n{p.Text}"));
        });
    }

    void Draw()
    {
        VisionResult.Text = "";
        bool clock = Choice.SelectedIndex==0;
        var rgb = Drawing.Pixels(clock);
        var bitmap = new WriteableBitmap(224,224);
        var bgra = new byte[224*224*4];
        int red = 0;
        for (int i=0,j=0; i<rgb.Length; i+=3,j+=4)
        {
            bgra[j]=rgb[i+2]; bgra[j+1]=rgb[i+1]; bgra[j+2]=rgb[i]; bgra[j+3]=255;
            if (rgb[i]>rgb[i+1]*2 && rgb[i]>rgb[i+2]*2) red++;
        }
        using (var stream = bitmap.PixelBuffer.AsStream()) stream.Write(bgra);
        bitmap.Invalidate();
        Preview.Source = bitmap;
        AutomationProperties.SetName(Preview,clock ? "Black and white clock showing three o’clock" : "Red stop sign against a blue sky");
        Pixels.Text = $"Pixel check   ·   {red/(224.0*224):P1} predominantly red   ·   No model";
    }

    Task Analyze(bool caption)
    {
        var input = JsonSerializer.Serialize(Choice.SelectedIndex==0);
        VisionResult.Text = "";
        string name = caption ? "ViT–GPT-2" : "MobileNet";
        return Run(name,true,async token => {
            var raw = (await Semantic.Run(caption ? "caption.ps1" : "vision.ps1",input,TimeSpan.FromSeconds(60),token)).Trim();
            var output = caption ? JsonSerializer.Deserialize<string>(raw.Split('\n').Last()) : raw;
            if (string.IsNullOrWhiteSpace(output)) throw new InvalidDataException();
            return () => VisionResult.Text = $"{name}\n{output}";
        });
    }

    void ClearConversation() { Stop(); HidePreview(); chat.Clear(); Prompt.Text = ""; Refresh(); Status.Text = "Conversation cleared."; }
    void ClearActivity() { history.Clear(); outcomes.Clear(); Refresh(); Status.Text = "Activity cleared."; }
    void ClearSession()
    {
        discardActivity = true;
        ReportPath.Text = GuidePath.Text = "";
        readiness.Clear(); CheckedAt.Text = "";
        ClearConversation(); ClearActivity(); RemoveSource(); Choice.SelectedIndex=0; Draw();
        Status.Text = "Session data cleared. Your manual mode preference is unchanged.";
    }
}
