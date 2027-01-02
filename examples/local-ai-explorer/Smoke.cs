using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Lait.Integration;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;

namespace Desk;

// Drives the real window. Models, downloads and the clipboard are fakes unless a run is asked for by name.
public sealed partial class Shell
{
    static void Require(bool ok,string what) { if (!ok) throw new InvalidOperationException(what); }
    bool Focused(object target) => FocusManager.GetFocusedElement(Nav.XamlRoot)==target;
    static async Task Press(Microsoft.UI.Xaml.Controls.Primitives.ButtonBase button)
    {
        Require(button.IsEnabled,$"{button.Name} {button.Content} is off");
        ((IInvokeProvider)FrameworkElementAutomationPeer.CreatePeerForElement(button).GetPattern(PatternInterface.Invoke)).Invoke();
        await Task.Yield();
    }
    async Task Settle() { do await Task.Delay(50); while (active!=null); }
    // TextChanged arrives after the current turn, as it would for a person typing.
    static async Task Type(TextBox box,string text)
    {
        if (box.Text==text) return;
        var done = new TaskCompletionSource();
        void Changed(object sender,TextChangedEventArgs args) => done.TrySetResult();
        box.TextChanged += Changed;
        box.Text = text;
        await Task.WhenAny(done.Task,Task.Delay(5000));
        box.TextChanged -= Changed;
    }
    static string Words(DependencyObject at) => string.Join("\n",Inside<TextBlock>(at).Where(t=>t.Text.Length>0).Select(t=>t.Text));
    static TextBlock[] Codes(DependencyObject at) => [.. Inside<TextBlock>(at).Where(t=>t.Tag is "code")];
    ContentDialog? Open() => VisualTreeHelper.GetOpenPopupsForXamlRoot(Nav.XamlRoot).Select(p=>p.Child as ContentDialog ?? Inside<ContentDialog>(p.Child).FirstOrDefault()).FirstOrDefault(d=>d!=null);
    async Task<ContentDialog> WaitForDialog()
    {
        for (int i=0; i<100; i++) { if (Open() is { } dialog) { await Task.Delay(400); return dialog; } await Task.Delay(50); }
        throw new InvalidOperationException("no dialog");
    }

    async void Smoke(object sender,RoutedEventArgs args)
    {
        Nav.Loaded -= Smoke;
        copyText = _ => throw new InvalidOperationException("No system clipboard in smoke tests");
        string stage = "start";
        void At(string text) => stage = text;
        string? Option(string name) => Environment.GetCommandLineArgs().SkipWhile(a=>a!=name).ElementAtOrDefault(1);
        try
        {
            await CheckShell(At);
            await CheckMachinePage(At);
            await CheckMyModels(At);
            await CheckFoundry(At);
            await CheckServers(At);
            await CheckStorage(At);
            await CheckClearing(At);
            if (Layout.Packaged)
            {
                At("bundled .NET");
                Require(typeof(object).Assembly.Location.StartsWith(AppContext.BaseDirectory,StringComparison.OrdinalIgnoreCase),"uses its own .NET");
            }
            await CheckScratch(At);
            if (Option("--foundry-model") is { } model) await CheckRealFoundry(At,Option("--foundry-cache") ?? Foundry.DefaultFolder,model,Option("--other-model"));
            if (Option("--server-model") is { } served) await CheckRealServer(At,served,Option("--other-model"),int.Parse(Option("--server-port") ?? "0"));
            await CheckLockedScratch(At);
            Environment.ExitCode = 0;
        }
        catch (Exception ex)
        {
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"failure.txt"),$"{stage}: {ex.GetType().Name} {ex.Message}");
            try { await Capture("failure"); } catch (Exception) { }
            Environment.ExitCode = 1;
        }
        finally { Close(); }
    }

    async Task CheckShell(Action<string> at)
    {
        at("home");
        Require(runs.Count==0 && scan==null && StatusCard.Visibility==Visibility.Collapsed && (string)HomeMain.Content=="Find my models","first state");
        Require(AutomationProperties.GetHeadingLevel(HomeTitle)==AutomationHeadingLevel.Level1 && AutomationProperties.GetHeadingLevel(Heading)==AutomationHeadingLevel.Level1,"headings");
        await Capture("home");
        await CheckNarrow("home-narrow",HomePage);
        at("every page");
        foreach (var place in places) for (int tab=0; tab<place.Pages.Length; tab++)
        {
            Go(place.Item,tab);
            await Task.Delay(50);
            Require(Pages.Children.Single(p=>p.Visibility==Visibility.Visible)==place.Pages[tab],$"{place.Title} {tab}");
            Require(places.All(p=>p.Tabs==null || p.Tabs.Visibility==(p==place ? Visibility.Visible : Visibility.Collapsed)),"tabs");
        }
        Go(PrivacyItem);
        await Capture("privacy");
        await CheckNarrow("privacy-narrow",PrivacyPage);

        at("cancel and late results");
        Go(TryItem);
        await Type(Input,"Keep this text");
        bool stale = false;
        var late = new TaskCompletionSource<Action>();
        var work = Run("Synthetic work.","Synthetic",_=>late.Task);
        Require(Cancel.Visibility==Visibility.Visible && Focused(Cancel) && Input.IsReadOnly && Input.IsEnabled && !ClearAll.IsEnabled,"busy");
        Require(await Run("Second.",null,_=>throw new InvalidOperationException())==null,"one at a time");
        var token = active!.Token;
        await Press(Cancel);
        OnPage(token,()=>stale = true);
        late.SetResult(()=>stale = true);
        Require(await work=="Cancelled" && !stale && runs[0].Outcome=="Cancelled" && !Input.IsReadOnly && Input.Text=="Keep this text","cancel");
        Require(Status.Text.StartsWith("Cancelled") && Dismiss.Visibility==Visibility.Visible,"message");
        await Press(Dismiss);
        Require(StatusCard.Visibility==Visibility.Collapsed,"dismissed");
        at("leaving a page stops its work");
        late = new();
        work = Run("Synthetic work.","Synthetic",_=>late.Task);
        Go(HomeItem);
        late.SetResult(()=>stale = true);
        await work;
        Require(!stale && active==null,"stopped");
        at("clearing the session while busy");
        late = new();
        work = Run("Synthetic work.","Synthetic",_=>late.Task);
        ClearSession();
        late.SetResult(()=>stale = true);
        Require(await work==null && !stale && runs.Count==0,"cleared");
    }

    async Task CheckMachinePage(Action<string> at)
    {
        at("PC page");
        Go(ThisPcItem);
        Require(PcFacts.Children.Count==0 && PcCaution.Visibility==Visibility.Collapsed && !ClearRuns.IsEnabled,"empty");
        await Capture("this-pc-empty");
        var (realAdapters,realPc) = (listAdapters,readPc);
        readPc = () => new("Synthetic 16-core processor with an unusually long marketing name (R) (TM)",32,34L<<30,20L<<30,22631,512L<<30);
        listAdapters = _ => Task.FromResult<Adapter[]>([new("GPU","Microsoft Basic Render Driver",0x1414,0x8C,true),
            new("GPU","Remote display",0x1234,1,false),new("GPU","Synthetic graphics card",0x10DE,1,true)]);
        Record("Summary \u00B7 synthetic-model","Completed",TimeSpan.FromSeconds(12.3));
        Record("Question \u00B7 a-very-long-model-name-with-many-parts-and-no-spaces-instruct-generic-cpu:12","Cancelled",TimeSpan.FromSeconds(3));
        await Press(CheckPc);
        await Settle();
        string Facts() => string.Join("\n",PcFacts.Children.Select(AutomationProperties.GetName));
        Require(PcSummary.Text=="Rough limit for a model: 10 GB","guide");
        Require(Facts().Contains("Synthetic graphics card") && !Facts().Contains("Basic Render") && !Facts().Contains("Remote display"),"software adapters");
        Require(Facts().Contains("(NPU). None found") && Facts().Contains("Too old for Windows") && PcCaution.Text.Contains("does not prove"),"plain results");
        Require(Runs.Children.Count==2 && runs.Count==2,"runs");
        await Capture("this-pc");
        await CheckNarrow("this-pc-narrow",ThisPcPage);
        confirm = (_,_,_) => Task.FromResult(false);
        await Press(ClearRuns);
        Require(runs.Count==2,"runs kept");
        confirm = (_,_,_) => Task.FromResult(true);
        await Press(ClearRuns);
        confirm = null;
        Require(runs.Count==0 && Runs.Children.Count==0 && !ClearRuns.IsEnabled,"runs cleared");
        at("PC page when a driver ends the check");
        listAdapters = _ => throw new InvalidDataException();
        await CheckMachine();
        Require(Facts().Contains("(GPU). Could not check") && Facts().Contains("Synthetic 16-core"),"partial result");
        at("PC page failure and cancel");
        readPc = () => throw new IOException();
        await CheckMachine();
        Require(Status.Text.StartsWith("Something went wrong") && PcFacts.Children.Count==0,"failure");
        readPc = realPc;
        listAdapters = async token => { await Task.Delay(-1,token); return []; };
        var pending = CheckMachine();
        Stop();
        await pending;
        Require(PcFacts.Children.Count==0 && CheckPc.IsEnabled,"cancel");
        at("real PC check in a child process");
        listAdapters = realAdapters;
        await CheckMachine();
        Require(Facts().Contains("Processor") && !Facts().Contains("Could not check") && !Facts().Contains("Basic Render"),"real check");
        await Capture("this-pc-real");
    }

    async Task CheckMyModels(Action<string> at)
    {
        var real = (modelFolders,openFolder,copyText,foundryInstalled);
        var root = Path.Combine(AppContext.BaseDirectory,$"smoke-my-models-{Guid.NewGuid():N}");
        string In(params string[] parts) { var path = Path.Combine([root,.. parts]); Directory.CreateDirectory(Path.GetDirectoryName(path)!); return path; }
        // A valid header with no settings, then filler.
        byte[] Gguf(byte fill,int size=2<<20) { var data = new byte[size]; Array.Fill(data,fill,24,size-24); "GGUF"u8.CopyTo(data); data[4]=3; return data; }
        IEnumerable<Border> Cards() => MyModelRows.Children.OfType<Border>();
        Border Card(string name) => Cards().Single(c=>AutomationProperties.GetName(c).StartsWith(name+"."));
        static Button More(Border card) => (Button)((StackPanel)((Grid)card.Child).Children[2]).Children[^1];
        static MenuFlyoutItem[] Choices(Border card) => [.. ((MenuFlyout)More(card).Flyout).Items.Cast<MenuFlyoutItem>()];
        static void Choose(MenuFlyoutItem item) => ((IInvokeProvider)new MenuFlyoutItemAutomationPeer(item)).Invoke();
        try
        {
            at("My models, nothing found");
            foundryInstalled = true;
            ModelFolder[] folders = [new(ModelScan.Foundry,Path.Combine(root,"foundry")),new(ModelScan.LmStudio,Path.Combine(root,"lm")),
                new(ModelScan.Ollama,Path.Combine(root,"ollama")),new(ModelScan.HuggingFace,Path.Combine(root,"hub"))];
            modelFolders = () => folders;
            await Type(StorageFolder,Path.Combine(root,"foundry"));
            ClearSession();
            await Type(StorageFolder,Path.Combine(root,"foundry"));
            Go(ModelsItem);
            Require(ScanCopies.Visibility==Visibility.Collapsed && MyModelRows.Children.Count==0 && ModelFilters.Visibility==Visibility.Collapsed,"empty");
            await Capture("my-models-empty");
            await Press(ScanModels);
            await Settle();
            Require(MyModelsState.Text=="No models found" && MyModelsNote.Text.Contains("Foundry Local, LM Studio, Ollama, Hugging Face"),"no apps");
            Go(HomeItem);
            Require(HomeTitle.Text=="No models on this PC yet" && (string)HomeMain.Content=="Get a model","home offers one");
            await Press(HomeMain);
            Require(GetModelPage.Visibility==Visibility.Visible,"to Get a model");
            Go(TryItem);
            Require(ModelName.Text=="No models that Explorer can run" && FindHere.Visibility==Visibility.Visible && !Summarize.IsEnabled,"nothing to try");
            await Press(FindHere);
            Require(GetModelPage.Visibility==Visibility.Visible,"on to Get a model");
            foundryInstalled = false;
            Go(TryItem);
            Refresh();
            Require((string)FindHere.Content=="Look again" && ModelFacts.Text.StartsWith("Save a small one"),"no way to get one here");
            Go(HomeItem);
            ShowHome();
            Require((string)HomeMain.Content=="Look again" && HomeText.Text.EndsWith("then look again."),"home says so too");
            foundryInstalled = true;
            Refresh();

            at("My models list");
            const string Tiny = "tiny-text-generic-cpu:1", Long = "A-very-long-model-name-with-many-parts-and-no-spaces-Instruct-Q4_K_M";
            File.WriteAllText(In("foundry","Microsoft","tiny-1","v1","inference_model.json"),$$"""{"Name":"{{Tiny}}"}""");
            File.WriteAllBytes(In("foundry","Microsoft","tiny-1","v1","model.onnx"),new byte[3<<20]);
            File.WriteAllBytes(In("lm","maker","One",Long+".gguf"),Gguf(1));
            File.WriteAllBytes(In("lm","maker","Two","Other.gguf"),Gguf(2));
            File.WriteAllText(In("lm","maker","Bad","Broken.gguf"),"not a model");
            File.WriteAllBytes(In("hub","models--org--copy","snapshots","11111111","copy.gguf"),Gguf(1));
            File.WriteAllBytes(In("hub","models--org--tensors","snapshots","22222222","model.safetensors"),new byte[5000]);
            File.WriteAllText(In("ollama","manifests","registry.ollama.ai","library","far","cloud"),"""{"schemaVersion":2,"layers":[]}""");
            Go(HomeItem);
            Go(ModelsItem);
            await Press(ScanModels);
            await Settle();
            Require(MyModelsState.Text.StartsWith("6 models") && MyModelsNote.Text.StartsWith("1 more runs online") && Cards().Count()==7 && ScanCopies.IsEnabled && AppFilter.Items.Count==5 && StorageLegend.Children.Count==3,"list");
            Require(!Cards().Any(c=>AutomationProperties.GetName(c).Contains(root)),"no paths");
            Require(AutomationProperties.GetName(Card("Broken")).Contains("could not be read") && string.Join('|',Runnable.Select(m=>m.Name).Order())==string.Join('|',new[]{Long,"Other",Tiny}.Order()),"only models that can run");
            Require(Choices(Card("far:cloud")).Length==1 && ((StackPanel)((Grid)Card("Broken").Child).Children[2]).Children.Count==2 && More(Card("far:cloud")).Visibility==Visibility.Collapsed,"no folder online, no Try for a broken file");
            await Capture("my-models");
            Button Use(string name) => (Button)((StackPanel)((Grid)Card(name).Child).Children[2]).Children[^2];
            Require(Use("Other").Visibility==Visibility.Visible && Choices(Card("Other"))[0].Visibility==Visibility.Collapsed,"button when wide");
            await CheckNarrow("my-models-narrow",ModelsPage);
            AppWindow.Resize(new(480,760));
            await Task.Delay(400);
            Require(Use("Other").Visibility==Visibility.Collapsed && Choices(Card("Other"))[0].Visibility==Visibility.Visible,"menu when narrow");
            AppWindow.Resize(new(1180,820));
            await Task.Delay(400);
            foundryInstalled = false;
            Require(Runnable.All(m=>m.App==ModelScan.LmStudio) && Runnable.Length==2,"no Foundry Local models without its part");
            foundryInstalled = true;
            string? opened = null;
            openFolder = path => opened = path;
            Choose(Choices(Card("Other"))[1]);
            Require(opened==Path.Combine(root,"lm","maker","Two"),"open folder");
            openFolder = _ => throw new IOException();
            Choose(Choices(Card("Other"))[1]);
            Require(Status.Text.StartsWith("Could not open the folder"),"folder gone");
            AppFilter.SelectedItem = ModelScan.LmStudio;
            Require(Cards().Count()==3,"filter");
            await Type(ModelSearch,"other");
            Require(Cards().Count()==1,"search");
            await Type(ModelSearch,"");
            Go(HomeItem);
            Require(HomeTitle.Text=="6 models on this PC" && Demo.Visibility==Visibility.Collapsed && HomeModels.Children.OfType<Border>().Count()==3,"home lists them");
            await Capture("home-found");

            at("My models code");
            Go(ModelsItem);
            AppFilter.SelectedIndex = 0;
            await Task.Delay(300);
            var used = Press(Use(Long));
            var dialog = await WaitForDialog();
            var code = Codes(dialog).Last();
            Button Named(string text) => Inside<Button>(dialog).Single(b=>b.Content as string==text);
            string copied = "";
            copyText = text => { copied = text; return true; };
            await Press(Named("Copy command"));
            Require(copied.StartsWith("./lait models use --id lm-studio:") && copied.EndsWith(@" --destination $HOME\MyApp") && Words(dialog).Contains("Command copied."),"copy command");
            await Capture("use-in-my-app",dialog);
            var kind = Inside<SelectorBar>(dialog).First();
            kind.SelectedItem = kind.Items[1];
            await Task.Delay(200);
            Require(code.Text.Contains("LocalServer(1234)") && code.Text.Contains("AskAsync") && Words(dialog).Contains("Developer page"),"C#");
            await Press(Named("Copy code"));
            Require(copied.Contains("AskAsync(\"NAME\"") && Words(dialog).Contains("Code copied."),"copy code");
            await Press(Named("Copy LocalServer.cs"));
            Require(copied.Contains("class LocalServer") && copied.Contains("MIT License"),"copy helper");
            await Capture("use-in-my-app-code",dialog);
            var bar = Inside<SelectorBar>(dialog).Last();
            bar.SelectedItem = bar.Items[1];
            await Task.Delay(100);
            await Press(Named("Copy local-server.mjs"));
            Require(code.Text.Contains("local-server.mjs") && copied.Contains("export async function ask"),"JavaScript");
            copyText = _ => throw new InvalidOperationException();
            await Press(Named("Copy code"));
            Require(Words(dialog).Contains("Could not copy"),"clipboard failure");
            AppWindow.Resize(new(480,760));
            await Capture("use-in-my-app-narrow",dialog);
            AppWindow.Resize(new(1180,820));
            dialog.Hide();
            await Task.Delay(400);

            at("My models duplicates");
            await Press(ScanCopies);
            await Settle();
            string Copies() => string.Join("\n",CopyRows.Children.Select(c=>c is TextBlock t ? t.Text : AutomationProperties.GetName(c)));
            Require(Copies().Contains("2 copies of one 2 MB file") && Copies().Contains("LM Studio: "+Long) && Copies().Contains("Hugging Face: org/copy") && !Copies().Contains("Other"),"one group");
            await Capture("my-models-duplicates");
            var pending = FindCopies();
            Stop();
            await pending;
            Require(CopyRows.Children.Count==0 && Status.Text.StartsWith("Cancelled"),"duplicate cancel");
            pending = FindMyModels();
            Stop();
            await pending;
            Require(scan==null && Cards().Count()==0 && Status.Text.StartsWith("Cancelled") && (string)ScanModels.Content=="Find my models","cancel");
            modelFolders = () => throw new IOException();
            await FindMyModels();
            Require(Status.Text.StartsWith("Something went wrong") && ScanModels.IsEnabled,"failure");

            at("My models to Try a model");
            modelFolders = () => folders;
            await FindMyModels();
            await Press((Button)((StackPanel)((Grid)Card("Other").Child).Children[2]).Children[0]);
            Require(TryPage.Visibility==Visibility.Visible && chosen?.Name=="Other" && ModelFacts.Text.StartsWith("LM Studio runs it"),"chosen");
            Require(ModelMenu.Items.OfType<RadioMenuFlyoutItem>().Count(i=>i.IsChecked)==1 && ModelMenu.Items.OfType<RadioMenuFlyoutItem>().Count()==3,"menu");
        }
        finally
        {
            (modelFolders,openFolder,copyText,foundryInstalled) = real;
            Open()?.Hide();
            if (Directory.Exists(root)) Directory.Delete(root,true);
        }
        ClearSession();
        Require(scan==null && chosen==null && MyModelRows.Children.Count==0 && StorageFolder.Text==Foundry.DefaultFolder,"cleared");
    }

    static InstalledModel Fake(string app,string name,string file,string folder) => new($"id-{name}",app,name,app==ModelScan.Foundry ? "Foundry Local" : "GGUF","ready","",folder,3<<20,new ModelFile[]{new(Path.Combine(folder,file),name,3<<20)});
    void UseModels(params InstalledModel[] models)
    {
        scan = new(models,new FolderReport[]{new(ModelScan.Foundry,@"C:\models","found",0)});
        chosen = models[0];
        Refresh();
    }

    async Task CheckFoundry(Action<string> at)
    {
        var real = (askFoundry,foundryInstalled);
        const string Good = "tiny-text-generic-cpu:1";
        var requests = new List<FoundryRequest>();
        try
        {
            at("Try a model, empty");
            Go(TryItem);
            Require(ModelName.Text=="No model chosen yet" && !Summarize.IsEnabled && ClearTry.Visibility==Visibility.Collapsed,"empty");
            await Capture("try-empty");
            at("Foundry Local not built in");
            foundryInstalled = false;
            var tiny = Fake(ModelScan.Foundry,Good,"model.onnx",@"C:\models\Microsoft\tiny\v1");
            UseModels(tiny,Fake(ModelScan.Ollama,"other:1b","blob",@"C:\ollama"));
            await Press(UseSample);
            await Task.Delay(200);
            Require(chosen?.Name=="other:1b" && Runnable.Length==1,"uses one that works");
            scan = scan! with { Models=new[]{tiny} };
            Refresh();
            Require(ModelFacts.Text==FoundryMissing && !Summarize.IsEnabled && UseInApp.Visibility==Visibility.Collapsed,"missing worker");
            foundryInstalled = true;
            UseModels(tiny,Fake(ModelScan.Ollama,"other:1b","blob",@"C:\ollama"));
            Refresh();
            Require(Summarize.IsEnabled && Input.Text==SampleNote && UseSample.Visibility==Visibility.Collapsed,"sample");

            at("summary with a fake model");
            bool drafted = false;
            askFoundry = async (request,progress,_,token) => {
                requests.Add(request);
                progress(new() { Draft="We will " });
                await Task.Delay(700,token);
                drafted = First.ResultTitle.Text.StartsWith("Draft") && First.ResultText.Text=="We will ";
                return new() { Done=true, Text="The plant sale is on 15 May. We will sell the old tools. If it rains, it moves indoors. Caf\u00e9 \u2713" };
            };
            var running = RunSummary();
            Require(Cancel.Visibility==Visibility.Visible && First.ResultNote.Text.StartsWith("Starting") && Input.IsReadOnly,"busy");
            await Capture("try-busy");
            await running;
            Require(drafted,"draft shown");
            Require(requests.Single() is { Action: "answer", Model: Good, Text: "", Cache: @"C:\models", History.Length: 0 } sent && string.Concat(sent.Parts)==SampleNote,"request");
            Require(First.ResultTitle.Text=="Summary" && First.ResultText.Text.EndsWith("Caf\u00e9 \u2713") && First.ResultFacts.Text.Contains(Good),"answer");
            Require(Words(First.Checks).Contains("We will not sell the old tools.") && Words(First.Checks).Contains("15 May") && Words(First.Checks).Contains("Nobody has offered") && Words(First.Checks).Contains("swapped names"),"sentences to check");
            Require(runs[0] is { Label: $"Summary \u00B7 {Good}", Outcome: "Completed" },"private list of runs");
            await Capture("try");
            await CheckNarrow("try-narrow",TryPage);
            await Press(UseInApp);
            var dialog = await WaitForDialog();
            Require(Codes(dialog).Single().Text.StartsWith("./lait models use") && Words(dialog).Contains("--model"),"next step");
            dialog.Hide();
            await Task.Delay(400);
            await Type(Input,SampleNote+" More.");
            await Task.Delay(50);
            Require(First.ResultTitle.Text=="Earlier summary","text changed after the summary");
            await Type(Input,SampleNote);
            await Task.Delay(50);
            Require(First.ResultTitle.Text=="Summary","same text again");

            foreach (var (name,answer,outcome,message) in new (string,Func<Task<FoundryReply>>,string,string)[]{
                ("cut-off answer",()=>Task.FromResult(new FoundryReply { Done=true, Error="cut-off" }),"Failed","discarded"),
                ("empty answer",()=>Task.FromResult(new FoundryReply { Done=true, Text=" " }),"Failed","without an answer"),
                ("model not saved",()=>Task.FromResult(new FoundryReply { Done=true, Error="not-saved" }),"Failed","not fully saved"),
                ("worker crash",()=>throw new InvalidDataException(),"Failed","stopped unexpectedly"),
                ("worker timeout",()=>throw new OperationCanceledException(),"Timed out","15 minutes")})
            {
                at(name);
                askFoundry = (_,progress,_,_) => { progress(new() { Draft="Roses are ordered" }); return answer(); };
                await RunSummary();
                await Task.Delay(50);
                Require(runs[0].Outcome==outcome && First.ResultNote.Text.Contains(message) && First.ResultEmpty.Visibility==Visibility.Visible,name);
                Require(First.ResultDone.Visibility==Visibility.Collapsed && Input.Text==SampleNote && Summarize.IsEnabled,"nothing kept");
                Require(First.ResultText.Text=="" && First.ResultFacts.Text=="" && First.Checks.Children.Count==0,"nothing hidden");
                if (name=="cut-off answer") await Capture("try-failed");
            }

            at("text in small parts");
            var lines = string.Join(" ",Enumerable.Range(1,40).Select(i=>$"Do not water bed number {i} before noon."));
            var split = Foundry.Split(lines)!;
            Require(split.Length>2 && split.All(p=>p.Length<=FoundryLimits.PartCharacters && p.EndsWith('.')) && string.Join(" ",split)==lines,"whole sentences");
            await Type(Input,lines);
            requests.Clear();
            askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Error="cut-off" }); };
            await RunSummary();
            Require(requests.Single().Parts.Length==split.Length && First.ResultDone.Visibility==Visibility.Collapsed,"one failed part means no result");
            await Type(Input,new string('x',FoundryLimits.PartCharacters+1));
            await RunSummary();
            Require(requests.Count==1 && First.ResultNote.Text.StartsWith("One sentence is longer"),"long sentence");
            at("copied text and clean text");
            await Type(Input,"The hall opens at seven and closes at nine.");
            askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true, Text="The hall opens at seven and closes at nine." });
            await RunSummary();
            Require(Words(First.Checks).Contains("Not shorter") ,"copied");

            at("cancelled answer");
            Action<FoundryReply>? late = null;
            askFoundry = async (_,progress,_,token) => { late = progress; await Task.Delay(-1,token); return new(); };
            running = RunSummary();
            await Task.Delay(100);
            Require(Focused(Cancel),"cancel has focus");
            await Press(Cancel);
            await running;
            Require(!Focused(Cancel),"focus moves on");
            late!(new() { Draft="Late" });
            await Task.Delay(50);
            Require(First.ResultNote.Text.StartsWith("Cancelled") && First.ResultDone.Visibility==Visibility.Collapsed && Input.Text.StartsWith("The hall"),"cancel");

            at("questions with earlier turns");
            Go(TryItem,1);
            Require(AskView.Visibility==Visibility.Visible && SummaryView.Visibility==Visibility.Collapsed && !Send.IsEnabled,"ask page");
            await Capture("ask-empty");
            requests.Clear();
            askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Text=$"Reply {requests.Count}" }); };
            async Task Ask(string text) { await Type(Question,text); await SendQuestion(); }
            for (int i=1; i<=5; i++) await Ask($"Question {i}");
            Require(Question.Text=="" && requests[0].History.Length==0 && string.Join('|',requests[4].History)=="Question 2|Reply 2|Question 3|Reply 3|Question 4|Reply 4","history order");
            await Task.Delay(200);
            Require(TalkScroll.ScrollableHeight-TalkScroll.VerticalOffset<1 && TalkScroll.ScrollableHeight>0 && Scroll.ScrollableHeight<1,"newest answer and question box in view");
            await Capture("ask");
            await CheckNarrow("ask-narrow",TryPage);
            askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true, Error="cut-off" });
            int before = Messages.Children.Count;
            await Ask("Unanswered question");
            Require(Messages.Children.Count==before && Question.Text=="Unanswered question" && AskHint.Text.Contains("discarded") && Focused(Question),"question given back");
            Refresh();
            Require(AskHint.Text.Contains("discarded"),"reason stays");
            askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Text="Fine" }); };
            Require(string.Concat(turns.SelectMany(t=>t.Text)).Length>0,"kept turns");
            await Ask("Short");
            Require(string.Join('|',requests[^1].History)=="Question 3|Reply 3|Question 4|Reply 4|Question 5|Reply 5","failed turn is not remembered");
            chosen = scan!.Models[1];
            Refresh();
            Require(turns.Count==0 && AskHint.Text.StartsWith("Each question stands alone"),"another model starts fresh");
            Require(Messages.Children[^1] is TextBlock { Text: var divider } && divider.StartsWith("Now asking other:1b"),"says so");

            at("clear text and answers");
            chosen = tiny;
            string? asked = null;
            confirm = (title,_,_) => { asked = title; return Task.FromResult(false); };
            await Press(ClearTry);
            Require(asked=="Clear text and answers?" && Messages.Children.Count>0,"kept");
            confirm = (_,_,_) => Task.FromResult(true);
            await Press(ClearTry);
            await Task.Delay(200);
            Require(Messages.Children.Count==0 && Input.Text=="" && Examples.Text=="" && !testing && First.ResultDone.Visibility==Visibility.Collapsed && ClearTry.Visibility==Visibility.Collapsed,"cleared");
            Require(First.ResultText.Text=="" && First.Checks.Children.Count==0 && askProblem==null,"nothing hidden after clearing");
        }
        finally { (askFoundry,foundryInstalled) = real; confirm = null; }
        ClearSession();
    }

    async Task CheckServers(Action<string> at)
    {
        using var fake = new FakeServer();
        ports[ModelScan.Ollama] = ports[ModelScan.LmStudio] = fake.Port;
        try
        {
            at("Ollama with a fake server");
            var ollama = Fake(ModelScan.Ollama,"tiny:1b","blob",@"C:\ollama");
            UseModels(ollama,Fake(ModelScan.LmStudio,"Notes-4B-Q4_K_M","Notes-4B-Q4_K_M.gguf",@"C:\lm"));
            Go(TryItem);
            Require(ModelFacts.Text.StartsWith("Ollama runs it") && InputHint.Text.Contains("online models"),"told first");
            await Type(Input,"The walk is on Sunday unless it rains.");
            fake.Names = ["tiny:1b","text-embedding-x"];
            fake.Reply = "<think>Hm.</think>\nThe walk is on Sunday if it rains.";
            Require(fake.Bodies.Count==0,"nothing sent before a click");
            await RunSummary();
            Require(First.ResultText.Text=="The walk is on Sunday if it rains." && Words(First.Checks).Contains("May be changed or missing"),$"summary: {First.ResultNote.Text}");
            Require(fake.Bodies.Single().Contains("Shorten this text.") && fake.Bodies.Single().Contains("tiny:1b"),"request");
            await Capture("try-ollama");
            at("another port");
            int free;
            using (var probe = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback,0)) { probe.Start(); free = ((System.Net.IPEndPoint)probe.LocalEndpoint).Port; }
            ports[ModelScan.Ollama] = free;
            await RunSummary();
            Require(First.ResultNote.Text.StartsWith($"Ollama did not answer on port {free}.") && ServerPort.Visibility==Visibility.Visible && ServerPort.Text==$"{free}" && (string)ServerPort.Header=="Ollama port","asks for the port");
            Require(Focused(ServerPort) && ServerPort.SelectedText==$"{free}","ready to type the port");
            await Capture("try-port");
            await CheckNarrow("try-port-narrow",TryPage);
            foreach (var bad in new[]{"","0","70000","12a"})
            {
                await Type(ServerPort,bad);
                await Task.Delay(50);
                Require(!Summarize.IsEnabled && !UseInApp.IsEnabled && (string)ServerPort.Description=="Use a number from 1 to 65535.",$"port {bad}");
            }
            await Type(ServerPort,"7000");
            await Type(ServerPort,"70000");
            await Task.Delay(50);
            Require(PortOf(ModelScan.Ollama)==free,"a half-typed port is not kept");
            await Type(ServerPort,$"{fake.Port}");
            await Task.Delay(50);
            await RunSummary();
            Require(First.ResultDone.Visibility==Visibility.Visible && ports[ModelScan.Ollama]==fake.Port && ServerPort.Visibility==Visibility.Collapsed,"uses that port");
            fake.Bodies.RemoveAt(1);
            at("an answer keeps its port");
            ports[ModelScan.Ollama] = free;
            var useOld = ShowUse(First.Model!,new(First.Job,First.ServerName,First.Port));
            var oldDialog = await WaitForDialog();
            Require(Codes(oldDialog)[1].Text.Contains($"LocalServer({fake.Port})") && Words(oldDialog).Contains($"uses port {fake.Port}"),"port of this answer");
            oldDialog.Hide();
            await useOld;
            await Task.Delay(400);
            ports[ModelScan.Ollama] = fake.Port;
            at("a port that answers with an error");
            fake.Status = 401;
            await RunSummary();
            Require(First.ResultNote.Text.Contains("The server answered 401.") && ServerPort.Visibility==Visibility.Visible && fake.Bodies.Count==1,First.ResultNote.Text);
            fake.Status = 200;
            at("code with another port");
            var usePort = ShowUse(ollama);
            var portDialog = await WaitForDialog();
            Require(Words(portDialog).Contains($"uses port {fake.Port}") && Codes(portDialog)[1].Text.Contains($"LocalServer({fake.Port})"),"code with that port");
            Require(!Words(portDialog).Contains("uses another port"),"no step for a port that is already there");
            var languages = Inside<SelectorBar>(portDialog).Last();
            languages.SelectedItem = languages.Items[1];
            await Task.Delay(100);
            Require(Codes(portDialog)[1].Text.Contains($"listModels({fake.Port})") && Codes(portDialog)[1].Text.Contains($"ask({fake.Port},"),"the same in JavaScript");
            portDialog.Hide();
            await usePort;
            await Task.Delay(400);
            at("Ollama without the model");
            fake.Names = ["tiny:1b-other"];
            await RunSummary();
            Require(First.ResultNote.Text.StartsWith("Ollama does not list this model") && fake.Bodies.Count==1,"exact name only");
            Require(ServerPort.Visibility==Visibility.Visible,"another app may have that port");
            at("server reply cut off");
            fake.Names = ["tiny:1b"];
            fake.Finish = "length";
            await RunSummary();
            Require(First.ResultNote.Text.Contains("discarded") && First.ResultDone.Visibility==Visibility.Collapsed,"cut off");
            fake.Finish = "stop";
            at("server cancel");
            fake.Hold = true;
            var pending = RunSummary();
            await Task.Delay(400);
            Stop();
            await pending;
            fake.Hold = false;
            Require(First.ResultNote.Text.StartsWith("Cancelled") && runs[0].Outcome=="Cancelled","cancel");

            at("LM Studio names");
            chosen = scan!.Models[1];
            Refresh();
            fake.Names = ["maker/notes-4b","other-3b"];
            fake.Reply = "Rain stops the walk.";
            await RunSummary();
            Require(First.ResultText.Text=="Rain stops the walk." && fake.Bodies[^1].Contains("maker/notes-4b"),"matched by file");
            Require(First.ResultFacts.Text.Contains("LM Studio name: maker/notes-4b"),"says which name answered");
            Require(serverNames[chosen!.Id]=="maker/notes-4b","name kept for the code");
            serverNames.Clear();
            int asked = fake.Bodies.Count;
            fake.Names = ["notes"];
            await RunSummary();
            Require(First.ResultNote.Text.StartsWith("Choose the name") && fake.Bodies.Count==asked,"does not guess a shorter name");
            fake.Names = ["one-3b","two-3b","text-embedding-x"];
            int sent = fake.Bodies.Count;
            await RunSummary();
            Require(First.ResultNote.Text.StartsWith("Choose the name") && ServerName.Visibility==Visibility.Visible && ServerName.Items.Count==2 && ServerPort.Visibility==Visibility.Visible && fake.Bodies.Count==sent,"asks when unclear");
            await Capture("try-choose-name");
            ServerName.SelectedIndex = 1;
            await RunSummary();
            Require(fake.Bodies[^1].Contains("two-3b") && First.ResultDone.Visibility==Visibility.Visible,"chosen name");
            at("names belong to one port");
            fake.Names = ["text-embedding-x"];
            await RunSummary();
            Require(First.ResultNote.Text.StartsWith("LM Studio offers no chat models") && ServerName.Visibility==Visibility.Collapsed && Focused(ServerPort) && serverNames.ContainsKey(chosen!.Id),"only the port to check");
            await Type(ServerPort,$"{free}");
            await Task.Delay(50);
            Require(!serverNames.ContainsKey(chosen!.Id),"no name from the other port");
            await Type(ServerPort,$"{fake.Port}");
            await Task.Delay(50);
            fake.Names = ["maker/notes-4b"];
            await RunSummary();
            Require(First.ServerName=="maker/notes-4b" && PortOf(ModelScan.LmStudio)==fake.Port,First.ResultNote.Text);
            Require(ServerPort.Visibility==Visibility.Collapsed,"no port box for the other app");
            await CheckCompare(at,fake,ollama);
            at("help with an answer");
            Require(First.Help.Visibility==Visibility.Visible && AskHelp.Visibility==Visibility.Collapsed,"help only beside an answer");
            var shown = (Flyout)Microsoft.UI.Xaml.Controls.Primitives.FlyoutBase.GetAttachedFlyout(First.Help);
            await Press(First.Help);
            await Task.Delay(300);
            Require(((StackPanel)shown.Content).Children.OfType<TextBlock>().Last().Text.Contains("next one is often faster"),"help for a server");
            shown.Hide();
            at("questions to a server stand alone");
            Go(TryItem,1);
            await Type(Question,"First?"); await SendQuestion();
            await Type(Question,"Second?"); await SendQuestion();
            Require(!fake.Bodies[^1].Contains("First?") && fake.Bodies[^1].Contains("Second?"),"single turn");
            at("server not running");
            fake.Dispose();
            await Type(Question,"Third?"); await SendQuestion();
            Require(AskHint.Text.StartsWith("LM Studio did not answer") && Question.Text=="Third?" && Focused(ServerPort),"not running");
            ClearSession();
            Require(ports.Count==0 && portOf==null && PortOf(ModelScan.LmStudio)==1234,"ports cleared");
        }
        finally { ports.Clear(); }
    }

    async Task CheckExamples(Action<string> at,FakeServer fake,InstalledModel one,InstalledModel two)
    {
        at("test with your own examples");
        Require(StartTest.Visibility==Visibility.Visible && TestView.Visibility==Visibility.Collapsed,"one text first");
        await Press(StartTest);
        await Task.Delay(50);
        Require(Testing && Focused(Examples) && Input.Visibility==Visibility.Collapsed && FieldsView.Visibility==Visibility.Collapsed && StartTest.Visibility==Visibility.Collapsed && !Summarize.IsEnabled && !UseInApp.IsEnabled && ExamplesHint.Text.StartsWith("First your texts"),"needs examples");
        Require(First.ResultTitle.Text.StartsWith("Earlier "),"older fields say so");
        other = null;
        ShowTry();
        await Capture("examples-empty");
        other = two;
        ShowTry();
        await Type(Examples,"text\tname\nHello\tAnn\textra");
        await Task.Delay(50);
        Require(!Summarize.IsEnabled && !UseInApp.IsEnabled && ExamplesHint.Text=="Row 2 has more columns than the first row.",ExamplesHint.Text);
        await Type(Examples,new string('x',60001));
        await Task.Delay(50);
        Require(!Summarize.IsEnabled && ExamplesHint.Text.StartsWith("That is too much text"),"cut off");
        await Type(Examples,"");
        await Task.Delay(50);
        await Press(UseSample);
        await Task.Delay(50);
        Require(Summarize.IsEnabled && (string)Summarize.Content=="Run the test with both" && ExamplesHint.Text.StartsWith("5 texts. Fields: customer, order number, delivery date, total. Blank") && Table()!.Rows.Length==5,ExamplesHint.Text);

        Require(ExamplesRead.Text.StartsWith("Row 2, as Explorer read it: Hi, this is Dana Whitfield.") && ExamplesRead.Text.EndsWith("customer: Dana Whitfield\norder number: 48213\ndelivery date: 11 March\ntotal: 64.50 euros"),ExamplesRead.Text);
        fake.Replies["notes-4b"] = new(new[]{ "{\"customer\": \"dana whitfield\", \"order number\": 48213, \"delivery date\": \"March 11\", \"total\": \"64.50 euros\"}",
            "{\"customer\": \"Omar Reyes\", \"order number\": \"51077\", \"delivery date\": null, \"total\": \"120 euros\"}","Sorry, I cannot.",
            "{\"customer\": \"Lucas Meyer\", \"order number\": null, \"delivery date\": \"2 June\", \"total\": \"89.90 euros\"}","{\"customer\": \"Greta Olsen\"}" });
        fake.Answers["other-3b"] = "{}";
        int sent = fake.Bodies.Count;
        await RunSummary();
        Require(fake.Bodies.Count==sent+10 && System.Text.Json.JsonDocument.Parse(fake.Bodies[sent]).RootElement.GetProperty("messages")[0].GetProperty("content").GetString()==FieldCheck.Ask(new Job(Fields: "customer, order number, delivery date, total").Names,SampleOrder),"one message for each text");
        Require(First.ResultTitle.Text=="13 of 20 values matched, 1 text failed" && Second.ResultTitle.Text=="6 of 20 values matched",First.ResultTitle.Text+" / "+Second.ResultTitle.Text);
        var words = Words(First.Checks);
        Require(words.Contains("Row 2: Hi, this is Dana") && words.Contains("You expected: 11 March\nThe model gave: March 11 (not in the text)") && words.Contains("No usable answer. The model did not reply with a form.")
            && words.Contains("You expected: 49560\nThe model gave: (empty)") && words.Contains("You expected: (empty)\nThe model gave: 2 June") && words.Contains("Values found: 9 of 14\nCorrectly left empty: 4 of 6\n1 text got no usable answer") && !words.Contains("Omar") && !words.Contains("blank cell"),words);
        Require(First.CopyResult.Visibility==Visibility.Collapsed && First.UseResult.Visibility==Visibility.Visible && First.ResultFacts.Text.Contains("5 of 5 texts") && First.ServerName=="notes-4b" && runs[0].Label.StartsWith("Test") && runs[0].Outcome=="Completed","facts");
        await Capture("examples");
        await CheckNarrow("examples-narrow",TryPage);
        var press = Press(First.UseResult);
        var dialog = await WaitForDialog();
        Require(Codes(dialog)[1].Text.Contains("FieldCheck.Ask(fields, text)") && Codes(dialog)[1].Text.Contains("\"delivery date\"") && !Codes(dialog)[1].Text.Contains("Dana"),"code for these fields");
        dialog.Hide();
        await press;
        await Task.Delay(400);

        at("test with examples, blank cells");
        await Type(Examples,"text\tcustomer\ttotal\nAnn paid 5 pounds.\tAnn\t");
        await Task.Delay(50);
        Require(First.ResultTitle.Text=="Earlier test: 13 of 20 values matched, 1 text failed","an older score says so");
        other = null;
        ShowTry();
        fake.Answers["notes-4b"] = "{\"customer\": \"Ann\", \"total\": \"9\"}";
        await RunSummary();
        Require(First.ResultTitle.Text=="1 of 1 values matched" && Words(First.Checks).Contains("1 blank cell was not checked.") && !Words(First.Checks).Contains("You expected"),Words(First.Checks));
        await Capture("examples-one");

        (chosen,other) = (two,null);
        ShowTry();
        Require(First.ResultTitle.Text=="Earlier test: 1 of 1 values matched","a score of another model says so");
        First.Fit(Examples.Text,Wanted,NameOf(one),one.Id+"2",false);
        Require(First.ResultTitle.Text.StartsWith("Earlier test"),"also one with the same name");
        (chosen,other) = (one,two);
        fake.Answers["other-3b"] = "{\"customer\": \"Ann\", \"total\": null}";
        ShowTry();
        Require((string)Summarize.Content=="Run the second model","the first has run");
        serverNames[one.Id] = "tiny:1b";
        ShowTry();
        Require((string)Summarize.Content=="Run the test with both" && First.ResultTitle.Text.StartsWith("Earlier test"),"another LM Studio name is another model");
        serverNames[one.Id] = "notes-4b";
        ShowTry();
        int only = fake.Bodies.Count;
        await RunSummary();
        Require(fake.Bodies.Count==only+1 && fake.Bodies[^1].Contains("other-3b") && First.ResultTitle.Text=="1 of 1 values matched" && Second.ResultTitle.Text=="1 of 1 values matched" && (string)Summarize.Content=="Run the test with both","only the second runs");
        other = null;
        chosen = one;
        ShowTry();

        at("test with examples, another model answers");
        await Type(Examples,SampleTable);
        await Task.Delay(50);
        fake.Used = "other-3b";
        int before = fake.Bodies.Count;
        await RunSummary();
        fake.Used = null;
        Require(fake.Bodies.Count==before+1 && First.ResultNote.Text.Contains("The server used other-3b instead") && runs[0].Outcome=="Failed","stops at once");
        fake.Names = ["notes-4b","other-3b"];
        before = fake.Bodies.Count;
        fake.HoldAfter = before+1;
        var changing = RunSummary();
        for (int i=0; i<200 && fake.Bodies.Count<fake.HoldAfter; i++) await Task.Delay(20);
        fake.Names = ["notes-4b-q4_k_m","other-3b"];
        fake.HoldAfter = int.MaxValue;
        await changing;
        Require(fake.Bodies.Count==before+1 && First.ResultFacts.Text.Contains("1 of 5 texts") && Words(First.Checks).Contains("LM Studio now offers this model as notes-4b-q4_k_m, not notes-4b"),First.ResultNote.Text+Words(First.Checks));
        fake.Names = ["notes-4b","other-3b","tiny:1b"];
        serverNames.Clear();

        at("test with examples, late answer");
        var real = (askFoundry,foundryInstalled,scan);
        int asked = 0;
        askFoundry = (_,_,_,_) => { if (++asked==2) Stop(); return Task.FromResult(new FoundryReply { Text="{}" }); };
        foundryInstalled = true;
        UseModels(Fake(ModelScan.Foundry,"a-generic-cpu:1","a",@"C:\foundry") with { Format=ModelScan.Foundry });
        await RunSummary();
        Require(asked==2 && First.ResultFacts.Text.Contains("1 of 5 texts") && runs[0].Outcome=="Cancelled",$"{asked} {First.ResultFacts.Text}");
        (askFoundry,foundryInstalled,scan) = real;
        chosen = one;
        Refresh();

        at("test with examples, cancelled");
        await Type(Examples,SampleTable);
        await Task.Delay(50);
        fake.HoldAfter = fake.Bodies.Count+2;
        var pending = RunSummary();
        for (int i=0; i<200 && fake.Bodies.Count<fake.HoldAfter; i++) await Task.Delay(20);
        await Task.Delay(100);
        Require(Examples.IsReadOnly && !EndTest.IsEnabled && Status.Text.EndsWith("text 2 of 5."),Status.Text);
        Stop();
        await pending;
        fake.HoldAfter = int.MaxValue;
        Require(First.ResultTitle.Text.Contains(" of ") && Words(First.Checks).Contains("Stopped after 1 of 5 texts. Cancelled.") && runs[0].Outcome=="Cancelled",First.ResultNote.Text+Words(First.Checks));
        at("test with examples, server error");
        fake.Status = 500;
        sent = fake.Bodies.Count;
        await RunSummary();
        fake.Status = 200;
        Require(First.ResultDone.Visibility==Visibility.Collapsed && First.ResultNote.Text.Contains("answered 500") && fake.Bodies.Count==sent,"does not repeat an error for every text");

        at("back to one text");
        await Press(EndTest);
        await Task.Delay(50);
        Require(!Testing && Focused(StartTest) && Input.Visibility==Visibility.Visible && Fields.Text==SampleFields && Examples.Text.Length>0,"both kept");
        other = two;
        ShowTry();
    }

    async Task CheckCompare(Action<string> at,FakeServer fake,InstalledModel ollama)
    {
        at("compare two models");
        static InstalledModel Studio(string name) => Fake(ModelScan.LmStudio,name,name+".gguf",@"C:\lm");
        var (one,two) = (Studio("Notes-4B-Q4_K_M"),Studio("Other-3B-Q4_K_M"));
        UseModels(one,two,ollama);
        serverNames.Clear();
        await Type(Input,"The walk is on Sunday unless it rains. Do not bring dogs.");
        First.Empty();
        await Task.Delay(50);
        Require(OtherView.Visibility==Visibility.Visible && OtherBar.Visibility==Visibility.Collapsed && Second.Visibility==Visibility.Collapsed && (string)Summarize.Content=="Summarize","one model at first");
        Require(otherMenu.Items.OfType<RadioMenuFlyoutItem>().Count()==2 && !otherMenu.Items.OfType<RadioMenuFlyoutItem>().Any(i=>ReferenceEquals(i.Tag,one)),"not with itself");
        int sent = fake.Bodies.Count;
        other = two;
        ShowTry();
        await Task.Delay(100);
        Require(fake.Bodies.Count==sent && OtherName.Text==two.Name && Second.Visibility==Visibility.Visible && First.Who.Text==one.Name && (string)Summarize.Content=="Summarize with both","chosen, nothing run");
        fake.Names = ["notes-4b","other-3b","tiny:1b"];
        fake.Answers["notes-4b"] = "The walk is on Sunday if it rains.";
        fake.Answers["other-3b"] = "The walk is on Sunday unless it rains. Do not bring dogs.";
        await RunSummary();
        Require(fake.Bodies.Count==sent+2 && fake.Bodies[^2].Contains("notes-4b") && fake.Bodies[^1].Contains("other-3b"),"one after the other");
        Require(First.ResultText.Text.Contains(" if ") && Second.ResultText.Text.Contains("unless") && Words(First.Checks).Contains("May be changed") && !Words(Second.Checks).Contains("May be changed"),"each with its own checks");
        Require(ServerName.Visibility==Visibility.Collapsed,"no old list of names");
        Require(runs[0].Label.EndsWith(two.Name) && runs[1].Label.EndsWith(one.Name),"both listed");
        await Capture("compare");
        await CheckNarrow("compare-narrow",TryPage);
        var press = Press(Second.UseResult);
        var dialog = await WaitForDialog();
        Require(Codes(dialog)[0].Text.Contains(two.Id) && Codes(dialog)[1].Text.Contains("other-3b"),"code for the second model");
        Require(Codes(dialog)[1].Text.Contains("Shorten this text.") && Codes(dialog)[1].Text.Contains("SummaryCheck") && !Codes(dialog)[1].Text.Contains("dogs"),"code for a summary, without the text");
        string taken = "";
        copyText = text => { taken = text; return true; };
        Inside<SelectorBar>(dialog).First().SelectedItem = Inside<SelectorBar>(dialog).First().Items[1];
        await Task.Delay(200);
        var check = Inside<Button>(dialog).Single(b=>b.Content as string=="Copy SummaryCheck.cs");
        await Press(check);
        Require(taken.Contains("class SummaryCheck") && taken.Contains("MIT License"),"copy the check");
        await Capture("use-summary-code",dialog);
        var bar = Inside<SelectorBar>(dialog).Last();
        bar.SelectedItem = bar.Items[1];
        await Task.Delay(100);
        Require(Codes(dialog)[1].Text.Contains("readFileSync") && Codes(dialog)[1].Text.Contains("Shorten this text.") && check.Visibility==Visibility.Collapsed,"the same in JavaScript");
        copyText = _ => false;
        dialog.Hide();
        await press;
        await Task.Delay(400);

        at("code keeps the name that answered");
        serverNames[two.Id] = "a\"b\\c";
        press = Press(Second.UseResult);
        dialog = await WaitForDialog();
        Require(Codes(dialog)[1].Text.Contains("AskAsync(\"other-3b\""),"the name of this answer");
        dialog.Hide();
        await press;
        await Task.Delay(400);
        AppWindow.Resize(new(480,760));
        await Task.Delay(400);
        press = ShowUse(two,new(new Job()));
        dialog = await WaitForDialog();
        Require(Codes(dialog)[1].Text.Contains("AskAsync(\"a\\\"b\\\\c\""),"unusual name is quoted");
        Inside<SelectorBar>(dialog).First().SelectedItem = Inside<SelectorBar>(dialog).First().Items[1];
        await Task.Delay(300);
        foreach (var button in Inside<Button>(dialog).Where(b=>b.Content is string s && s.StartsWith("Copy ") && b.ActualWidth>0))
            Require(button.TransformToVisual(dialog).TransformPoint(new(button.ActualWidth,0)).X<=dialog.ActualWidth,$"{button.Content} fits");
        await Capture("use-summary-narrow",dialog);
        dialog.Hide();
        await press;
        AppWindow.Resize(new(1180,820));
        await Task.Delay(400);
        serverNames[two.Id] = "other-3b";

        at("own instruction");
        await Press(EditPrompt);
        Require(PromptView.Visibility==Visibility.Visible && !Summarize.IsEnabled && Focused(Prompt),"needs an instruction");
        const string Own = "List only the \"tasks\".";
        await Type(Prompt,Own);
        await Task.Delay(50);
        Require((string)Summarize.Content=="Run with both" && First.ResultTitle.Text=="Earlier summary","ready to run");
        sent = fake.Bodies.Count;
        fake.Answers["notes-4b"] = "Bring no dogs.";
        await RunSummary();
        Require(fake.Bodies.Count==sent+2 && fake.Bodies.Skip(sent).All(b=>{ using var json = System.Text.Json.JsonDocument.Parse(b); return json.RootElement.GetProperty("messages")[0].GetProperty("content").GetString()==$"{Own}\nText: {Input.Text}"; }),"exactly this instruction, to both");
        Require(First.ResultTitle.Text=="Answer" && First.ResultText.Text=="Bring no dogs." && Words(First.Checks).StartsWith("Explorer can only check summaries and fields") && (string)First.CopyResult.Content=="Copy answer","no summary check");
        await Capture("own-instruction");
        await CheckNarrow("own-instruction-narrow",TryPage);
        press = Press(Second.UseResult);
        dialog = await WaitForDialog();
        Require(Codes(dialog)[1].Text.Contains("List only the \\\"tasks\\\".\\nText: ") && !Codes(dialog)[1].Text.Contains("SummaryCheck") && Inside<Button>(dialog).Any(b=>b.Content as string=="Copy my instruction"),"code with this instruction");
        dialog.Hide();
        await press;
        await Task.Delay(400);
        await Type(Input,new string('x',7990));
        await Task.Delay(50);
        Require(!Summarize.IsEnabled && InputCount.Text.StartsWith($"{7990:N0} of ") && InputCount.Text.EndsWith("Too long with this instruction"),"too long together");
        await Type(Input,new string('x',8100));
        await Task.Delay(50);
        Require(Input.Text.Length==8100 && !Summarize.IsEnabled,"a long paste is not shortened");
        await Type(Input,"The walk is on Sunday unless it rains. Do not bring dogs.");
        await Type(Prompt,Prompts.Shorten);
        await Task.Delay(50);
        Require((string)Summarize.Content=="Summarize with both","the original is a summary");
        await Press(ResetPrompt);
        Require(PromptView.Visibility==Visibility.Collapsed && Prompt.Text=="" && Focused(EditPrompt),"back to summaries");

        at("fill in fields");
        await Type(Prompt,"");
        Go(TryItem,2);
        await Task.Delay(50);
        Require(FieldsView.Visibility==Visibility.Visible && OwnView.Visibility==Visibility.Collapsed && EditPrompt.Visibility==Visibility.Collapsed && AskView.Visibility==Visibility.Collapsed && !Summarize.IsEnabled,"needs fields");
        Require(First.ResultTitle.Text.StartsWith("Earlier "),"an older result says so");
        foreach (var bad in new[]{"a, A","a,b,c,d,e,f","!"})
        {
            await Type(Fields,bad);
            await Task.Delay(50);
            Require(!Summarize.IsEnabled && !UseInApp.IsEnabled && FieldsHint.Text.StartsWith("Use up to 5 different"),bad);
        }
        await Type(Fields,"");
        await Type(Input,"");
        await Task.Delay(50);
        await Press(UseSample);
        await Task.Delay(50);
        Require(Fields.Text==SampleFields && Input.Text==SampleOrder && Summarize.IsEnabled && (string)Summarize.Content=="Fill in with both","sample");
        sent = fake.Bodies.Count;
        fake.Answers["notes-4b"] = "<think>Hm.</think>```json\n{\"customer\": \"Dana Whitfield\", \"order_number\": 48213, \"order date\": \"3 April\", \"delivery date\": null, \"total\": \"64.50 euros\"}\n```";
        fake.Answers["other-3b"] = "{\"customer\": {\"first\": \"Dana\"}}";
        await RunSummary();
        Require(fake.Bodies.Count==sent+2 && System.Text.Json.JsonDocument.Parse(fake.Bodies[^1]).RootElement.GetProperty("messages")[0].GetProperty("content").GetString()==FieldCheck.Ask(new Job(Fields: SampleFields).Names,SampleOrder),"the same message as the code to copy");
        Require(First.ResultTitle.Text=="Fields" && First.ResultText.Visibility==Visibility.Collapsed && (string)First.CopyResult.Content=="Copy as JSON","rows, not JSON");
        Require(AutomationProperties.GetName(First.CopyResult).StartsWith("Copy as JSON from "),"spoken name of the copy button");
        var rows = Words(First.Checks);
        Require(rows.Contains("I placed order 48213 on 3 March") && rows.Contains("Not in your text in these words") && rows.Contains("Left empty") && rows.Contains("wrong field"),rows);
        using (var copied = System.Text.Json.JsonDocument.Parse(First.ResultText.Text))
            Require(copied.RootElement.GetProperty("order number").GetString()=="48213" && copied.RootElement.GetProperty("delivery date").ValueKind==System.Text.Json.JsonValueKind.Null,"JSON to copy");
        Require(Second.ResultNote.Text.StartsWith("The model did not give one plain value for customer. Nothing was kept."),"refused form");
        await Capture("fields");
        await CheckNarrow("fields-narrow",TryPage);
        press = Press(First.UseResult);
        dialog = await WaitForDialog();
        Require(Codes(dialog)[1].Text.Contains("FieldCheck.Ask(fields, text)") && Codes(dialog)[1].Text.Contains("\"order number\"") && !Codes(dialog)[1].Text.Contains("Dana"),"code for the fields");
        Inside<SelectorBar>(dialog).First().SelectedItem = Inside<SelectorBar>(dialog).First().Items[1];
        await Task.Delay(200);
        copyText = text => { taken = text; return true; };
        await Press(Inside<Button>(dialog).Single(b=>b.Content as string=="Copy FieldCheck.cs"));
        Require(taken.Contains("class FieldCheck") && taken.Contains("MIT License"),"copy the field check");
        copyText = _ => false;
        await Capture("use-fields-code",dialog);
        dialog.Hide();
        await press;
        await Task.Delay(400);
        press = ShowUse(Fake(ModelScan.Foundry,"a-generic-cpu:1","a",@"C:\foundry"),new(First.Job));
        dialog = await WaitForDialog();
        Require(Codes(dialog)[1].Text.Contains("ReplyAsync(FieldCheck.Ask") && Codes(dialog)[1].Text.Contains("class FindFields") && Codes(dialog)[1].Text.Contains("text), stop)") && Codes(dialog)[1].Text.Contains("throw new InvalidDataException") && Words(dialog).Contains("if (command == \"check\")") && Words(dialog).Contains("does not fill in fields yet"),"Foundry Local code");
        dialog.Hide();
        await press;
        await Task.Delay(400);
        foreach (var code in new[]{ TriedCode(one,new(new Job(Fields: "NAME, total")),"notes-4b",1234) }.SelectMany(c=>new[]{c.CSharp,c.JavaScript}))
            Require(code.Contains("\"NAME\", \"total\"") && code.Contains("\"notes-4b\"") == (one.App==ModelScan.LmStudio),"a field can be called NAME");
        Require(TriedCode(one,new(new Job(Fields: "total")),null,1234).JavaScript.Contains("```(?:json)?"),"JavaScript takes a fenced form too");
        Mark(DemoText,"Order 2011 has 11 lamps.",new[]{ (15,2) });
        Require(DemoText.TextHighlighters[0].Ranges[0].StartIndex==15,"marks the value, not the same digits before it");
        Mark(DemoText,"The walk goes ahead on Sunday unless it rains.");
        Go(ModelsItem);
        await Task.Delay(200);
        MyModelRows.Children.Add(ModelRow(one));
        await Task.Delay(200);
        await Press(Inside<Button>(MyModelRows.Children[^1]).First(b=>b.Content as string=="Try"));
        await Task.Delay(100);
        Require(Filling,"stays on the same tab");
        other = null;
        ShowTry();
        await Task.Delay(100);
        await Capture("fields-one");
        other = two;
        ShowTry();
        await CheckExamples(at,fake,one,two);
        Go(TryItem);
        await Type(Input,"The walk is on Sunday unless it rains. Do not bring dogs.");
        fake.Answers["notes-4b"] = "The walk is on Sunday if it rains.";
        fake.Answers["other-3b"] = "The walk is on Sunday unless it rains. Do not bring dogs.";
        await RunSummary();
        Require(First.ResultText.Visibility==Visibility.Visible && First.ResultTitle.Text=="Summary","a summary shows its text again");

        at("compare, first fails");
        fake.Names = ["other-3b"];
        fake.Answers.Remove("notes-4b");
        await RunSummary();
        Require(First.ResultNote.Text.StartsWith("Choose the name") && Second.ResultDone.Visibility==Visibility.Visible && ((string)ServerName.Header).Contains(one.Name),"second still runs");
        at("compare, same name for both");
        fake.Names = ["other-3b","another-3b"];
        serverNames[one.Id] = serverNames[two.Id] = "other-3b";
        sent = fake.Bodies.Count;
        await RunSummary();
        Require(First.ResultDone.Visibility==Visibility.Visible && Second.ResultNote.Text.StartsWith("Both models have") && fake.Bodies.Count==sent+1 && ((string)ServerName.Header).Contains(two.Name),"does not compare a model with itself");
        serverNames.Clear();

        at("compare, cancelled");
        First.Empty();
        fake.Names = ["notes-4b","other-3b","tiny:1b"];
        fake.Hold = true;
        var pending = RunSummary();
        await Task.Delay(400);
        Require(Second.ResultNote.Text.StartsWith("Waiting for"),"second waits");
        Stop();
        await pending;
        fake.Hold = false;
        Require(First.ResultNote.Text.StartsWith("Cancelled") && Second.ResultNote.Text=="Not started." && active==null,"cancel stops both");
        await Task.Delay(200);
        pending = RunSummary();
        for (int i=0; i<100 && First.ResultDone.Visibility!=Visibility.Visible; i++) { await Task.Delay(10); if (First.ResultDone.Visibility==Visibility.Visible) fake.Hold = true; }
        fake.Hold = true;
        await Task.Delay(100);
        if (active!=null)
        {
            Stop();
            await pending;
            Require(First.ResultDone.Visibility==Visibility.Visible && Second.ResultDone.Visibility==Visibility.Collapsed,"finished summary stays");
        }
        fake.Hold = false;
        await pending;

        at("compare, cancelled but not cleaned up");
        var realAsk = askFoundry;
        int started = 0;
        askFoundry = async (_,_,_,token) => {
            started++;
            try { await Task.Delay(-1,token); } catch (OperationCanceledException) { }
            throw new ScratchCleanupException();
        };
        InstalledModel Saved(string name) => Fake(ModelScan.Foundry,name,name,@"C:\foundry") with { Format=ModelScan.Foundry };
        UseModels(Saved("a-generic-cpu:1"),Saved("b-generic-cpu:1"));
        foundryInstalled = true;
        (chosen,other) = (scan!.Models[0],scan.Models[1]);
        ShowTry();
        pending = RunSummary();
        await Task.Delay(200);
        Stop();
        await pending;
        Require(started==1 && Second.ResultNote.Text=="Not started." && CleanupWarning.Visibility==Visibility.Visible,"the second does not start");
        CleanupWarning.Visibility = Visibility.Collapsed;
        askFoundry = realAsk;
        UseModels(one,two,ollama);
        (chosen,other) = (one,two);
        ShowTry();

        at("compare, changing models");
        await RunSummary();
        other = ollama;
        ShowTry();
        Require(Second.ResultDone.Visibility==Visibility.Collapsed && Second.ResultText.Text=="" && First.ResultDone.Visibility==Visibility.Visible,"old second summary is gone");
        Require(InputHint.Text.StartsWith("LM Studio and Ollama can be set"),"both apps named");
        Go(TryItem,1);
        Require(OtherView.Visibility==Visibility.Collapsed,"only for summaries");
        Go(TryItem);
        await Press(RemoveOther);
        Require(other==null && Second.Visibility==Visibility.Collapsed && Focused(AddOther) && First.UseResult.Visibility==Visibility.Collapsed,"removed");
        fake.Answers.Clear();
    }

    async Task CheckStorage(Action<string> at)
    {
        var real = (askFoundry,foundryInstalled,freeSpace,modelFolders);
        var root = Path.Combine(AppContext.BaseDirectory,$"smoke-get-{Guid.NewGuid():N}");
        const string Saved = "tiny-text-generic-cpu:1", New = "new-text-generic-cpu:2", Big = "big-text-generic-cpu:1", NoTerms = "no-terms-generic-cpu:1";
        var requests = new List<FoundryRequest>();
        Button? Get(string id) => ((Grid)CatalogRows.Children.OfType<Border>().Single(c=>AutomationProperties.GetName(c).StartsWith(id+".")).Child).Children.OfType<Button>().SingleOrDefault();
        try
        {
            at("Get a model, empty");
            foundryInstalled = false;
            ClearSession();
            Go(ModelsItem,1);
            Require(StorageState.Text==FoundryMissing && !LookUp.IsEnabled,"missing worker");
            foundryInstalled = true;
            modelFolders = () => [];
            freeSpace = _ => 100L<<30;
            await Type(StorageFolder,root);
            ShowCatalog();
            Refresh();
            Require(StorageState.Text.StartsWith("Asks Microsoft") && CatalogRows.Children.Count==0,"empty");
            await Capture("get-empty");
            at("model list failure and cancel");
            askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true, Models=[] });
            await Press(LookUp);
            await Settle();
            Require(StorageState.Text.Contains("could not be reached"),"offline");
            askFoundry = async (_,_,_,token) => { await Task.Delay(-1,token); return new(); };
            var pending = LookUpDetails();
            Stop();
            await pending;
            Require(StorageState.Text.StartsWith("Cancelled") && catalogEntries.Length==0,"cancel");

            at("model list");
            askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Models=[
                new(Saved,"chat-completion","apache-2.0","Terms at <https://example.com/license>.",3,true,"CPU"),
                new(New,"chat-completion","MIT","",2048,false,"CPU"), new(Big,"chat-completion","MIT","",95000,false,"CPU"),
                new(NoTerms,"chat-completion","","",900,false,"CPU"), new("gpu-text:1","chat-completion","MIT","",100,false,"GPU"),
                new("speech:1","automatic-speech-recognition","MIT","",100,false,"CPU"), new("../bad","chat-completion","MIT","",1,false,"CPU")] }); };
            var catalog = askFoundry;
            await LookUpDetails();
            Require(requests.Single() is { Action: "catalog" } && requests[0].Cache==root,"request");
            Require(string.Join('|',candidates.Select(c=>c.Id))==$"{NoTerms}|{New}|{Big}","text models only");
            Require(Get(NoTerms)==null && Get(Big)==null && Get(New)!=null,"no license or no space means no button");
            await Capture("get");
            await CheckNarrow("get-narrow",GetModelPage);

            at("download needs a yes");
            requests.Clear();
            var press = Press(Get(New)!);
            var dialog = await WaitForDialog();
            Require(Words(dialog).Contains("Size: 2 GB") && Words(dialog).Contains("License: MIT") && Words(dialog).Contains(root),"question");
            Require(dialog.DefaultButton==ContentDialogButton.Close,"safe default");
            await Capture("get-confirm",dialog);
            dialog.Hide();
            await Task.Delay(400);
            Require(requests.Count==0 && active==null,"declined");
            confirm = (_,_,_) => { catalogEntries = []; ShowCatalog(); return Task.FromResult(true); };
            var row = Get(New)!;
            await Press(row);
            await Settle();
            Require(requests.Count==0,"list changed while asking");
            await LookUpDetails();
            requests.Clear();
            confirm = (_,_,_) => Task.FromResult(true);
            at("fake download, cancelled");
            askFoundry = async (request,progress,_,token) => { requests.Add(request); progress(new() { Percent=41.6 }); await Task.Delay(-1,token); return new(); };
            await Press(Get(New)!);
            await Task.Delay(200);
            Require(Status.Text.EndsWith("42%") && requests.Single() is { Action: "download", Model: New, ApprovedMb: 2048, ApprovedLicense: "MIT" },"progress");
            Require(!Get(New)!.IsEnabled,"rows are off while busy");
            await Capture("get-downloading");
            Stop();
            await Settle();
            Require(Status.Text.StartsWith("Download cancelled") && Get(New)!=null,"download cancel");
            at("fake download, changed terms");
            askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true, Error="changed" });
            await Press(Get(New)!); await Settle();
            Require(Status.Text.Contains("Nothing was downloaded"),"changed terms");
            at("fake download, finished");
            askFoundry = (_,_,_,_) => {
                var folder = Directory.CreateDirectory(Path.Combine(root,"Microsoft","new-2","v2")).FullName;
                File.WriteAllText(Path.Combine(folder,"inference_model.json"),$$"""{"Name":"{{New}}"}""");
                File.WriteAllBytes(Path.Combine(folder,"model.onnx"),new byte[3<<20]);
                return Task.FromResult(new FoundryReply { Done=true });
            };
            await Press(Get(New)!);
            for (int i=0; i<100 && !Status.Text.Contains("is saved"); i++) await Task.Delay(50);
            Require(Status.Text.StartsWith($"{New} is saved") && chosen?.Name==New && candidates.All(c=>c.Id!=New),"finished and chosen");
            Go(ModelsItem);
            Require(MyModelRows.Children.OfType<Border>().Any(c=>AutomationProperties.GetName(c).Contains("License: MIT")),"license beside a saved model");
            at("command for a model in a folder of your own");
            var shownUse = ShowUse(chosen!);
            dialog = await WaitForDialog();
            Require(Codes(dialog)[0].Text==$"./lait models use --id other-folder:{New} --directory {ModelGuide.Quote(root)} --destination $HOME\\MyApp","names the folder");
            dialog.Hide();
            await shownUse;
            at("same model in two folders");
            var other = Path.Combine(root,"other","Microsoft","new-2","v2");
            Directory.CreateDirectory(other);
            foreach (var part in Directory.GetFiles(Path.Combine(root,"Microsoft","new-2","v2"))) File.Copy(part,Path.Combine(other,Path.GetFileName(part)));
            modelFolders = () => [new(ModelScan.Foundry,Path.Combine(root,"other"))];
            await Type(StorageFolder,Path.Combine(root,"own"));
            Go(ModelsItem,1);
            askFoundry = catalog;
            await LookUpDetails();
            askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true });
            confirm = (_,_,_) => Task.FromResult(true);
            await Press(Get(New)!);
            for (int i=0; i<100 && !Status.Text.Contains("was downloaded"); i++) await Task.Delay(50);
            Require(Status.Text.Contains("not in the list yet"),"does not claim the other copy");
        }
        finally
        {
            (askFoundry,foundryInstalled,freeSpace,modelFolders) = real;
            confirm = null;
            Open()?.Hide();
            if (Directory.Exists(root)) Directory.Delete(root,true);
        }
        ClearSession();
    }

    async Task CheckClearing(Action<string> at)
    {
        at("clear the session");
        Go(TryItem);
        await Type(Input,"Private note");
        Record("Synthetic","Completed",TimeSpan.FromSeconds(1));
        Go(PrivacyItem);
        var press = Press(ClearAll);
        var dialog = await WaitForDialog();
        await Capture("clear-confirm",dialog);
        dialog.Hide();
        await Task.Delay(300);
        Require(Input.Text=="Private note" && runs.Count==1,"kept");
        confirm = (_,_,_) => Task.FromResult(true);
        await Press(ClearAll);
        await Task.Delay(100);
        confirm = null;
        Require(Input.Text=="" && runs.Count==0 && scan==null && Status.Text=="Session cleared.","cleared");
        Require(ServerName.Items.Count==0 && ServerName.Visibility==Visibility.Collapsed && ModelSearch.Text=="","names cleared");
    }

    async Task CheckLockedScratch(Action<string> at)
    {
        at("temporary folder that cannot be removed");
        string? file = null;
        FileStream? held = null;
        try
        {
            Require(CleanupWarning.Visibility==Visibility.Collapsed,"no warning yet");
            bool delivered = false;
            await Run("Synthetic work.","Synthetic",async _=>{
                await WorkerScratch.WithDirectory(path=>{
                    Directory.CreateDirectory(path);
                    file = Path.Combine(path,"locked.txt");
                    held = new(file,FileMode.CreateNew,FileAccess.Write,FileShare.None);
                    ClearSession();
                    return Task.FromResult("synthetic");
                });
                return ()=>delivered = true;
            });
            Require(!delivered && File.Exists(file),"result discarded");
            Go(TryItem);
            Require(CleanupWarning.Visibility==Visibility.Visible && CleanupWarning.IsOpen && !CleanupWarning.Message.Contains(file!) && runs.Count==0,"warning stays");
            await Capture("cleanup-warning");
        }
        finally
        {
            if (held!=null) { held.Dispose(); File.Delete(file!); Directory.Delete(Path.GetDirectoryName(file!)!); }
        }
    }

    // Every control needs a name, keyboard focus and room at the narrow size.
    async Task CheckNarrow(string capture,FrameworkElement page)
    {
        AppWindow.Resize(new(480,760));
        await Task.Delay(400);
        await Capture(capture);
        double X(FrameworkElement element) => element.TransformToVisual(Nav).TransformPoint(new()).X;
        double left = X(Scroll), right = left+Scroll.ViewportWidth;
        foreach (var element in Visible(page).ToArray())
        {
            if (element is TextBlock or Control) Require(X(element)>=left-1 && X(element)+element.ActualWidth<=right+1,$"{capture}: {element.GetType().Name} {element.Name} is outside the page");
            if (element is not (Button or ComboBox or TextBox)) continue;
            var name = FrameworkElementAutomationPeer.CreatePeerForElement(element).GetName();
            Require(!string.IsNullOrWhiteSpace(name),$"{capture}: {element.Name} has no name");
            if (((Control)element).IsEnabled) Require(((Control)element).Focus(FocusState.Keyboard),$"{capture}: {name} cannot take focus");
        }
        AppWindow.Resize(new(1180,820));
        await Task.Delay(400);

        static IEnumerable<FrameworkElement> Visible(DependencyObject at)
        {
            if (at is not FrameworkElement { Visibility: Visibility.Visible } element) yield break;
            if (element.ActualWidth>0) yield return element;
            // Parts inside a control are the control's own business.
            if (element is Button or ComboBox or TextBox or SelectorBar) yield break;
            for (int i=0; i<VisualTreeHelper.GetChildrenCount(at); i++)
                foreach (var child in Visible(VisualTreeHelper.GetChild(at,i))) yield return child;
        }
    }
}
