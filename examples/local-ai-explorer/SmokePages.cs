using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics.Imaging;
using Lait.Integration;

namespace Desk;

// Checks for This PC, own pictures, Foundry Local, Model storage and My models. Models, downloads and the clipboard are fakes.
public sealed partial class Shell
{
    static void Require(bool ok,string what) { if (!ok) throw new InvalidOperationException(what); }
    bool Focused(object target) => FocusManager.GetFocusedElement(Nav.XamlRoot)==target;
    static async Task Press(Button button)
    {
        ((IInvokeProvider)new ButtonAutomationPeer(button)).Invoke();
        await Task.Yield();
    }
    async Task Settle() { while (active!=null) await Task.Delay(20); await Task.Delay(50); }

    // TextChanged arrives after the current turn, as it would for a person typing.
    async Task Type(string text)
    {
        FoundryText.Text = text;
        for (int i=0; i<100 && FoundryRun.IsEnabled!=(text.Trim().Length>0); i++) await Task.Delay(20);
        await Task.Delay(50);
    }

    async Task CheckPages(Action<string> at)
    {
        Manual.IsOn = false;
        ClearSession();
        await CheckMachinePage(at);
        await CheckPictures(at);
        await CheckFoundryPages(at);
        await CheckMyModels(at);
        ClearSession();
    }

    async Task CheckMachinePage(Action<string> at)
    {
        at("PC page empty state");
        Go(11);
        Require(PcState.Text.StartsWith("Not checked") && PcFactsList.Children.Count==0 && PcCaution.Visibility==Visibility.Collapsed,"empty");
        await Capture("this-pc-empty");
        var (realAdapters,realPc) = (listAdapters,readPc);
        readPc = () => new("Synthetic 16-core processor with an unusually long marketing name (R) (TM)",32,34L<<30,20L<<30,22631,512L<<30);
        listAdapters = _ => Task.FromResult<Adapter[]>([new("GPU","Microsoft Basic Render Driver",0x1414,0x8C,true),
            new("GPU","Remote display",0x1234,1,false),new("GPU","Synthetic graphics card",0x10DE,1,true)]);
        at("PC page with fake parts");
        await CheckMachine();
        string Facts() => string.Join("\n",PcFactsList.Children.Select(AutomationProperties.GetName));
        Require(Facts().Contains("Synthetic graphics card") && !Facts().Contains("Basic Render") && !Facts().Contains("Remote display"),"software adapters");
        Require(Facts().Contains("(NPU). None found") && Facts().Contains("Too old for Windows") && PcCaution.Text.Contains("does not prove"),"plain results");
        await Capture("this-pc");
        await CheckNarrow("this-pc-narrow",11);
        at("PC page when a driver ends the check");
        listAdapters = _ => throw new InvalidDataException();
        await CheckMachine();
        Require(history[0].Outcome=="Completed" && Facts().Contains("(GPU). Could not check") && Facts().Contains("Synthetic 16-core"),"partial result");
        at("PC page failure and cancel");
        readPc = () => throw new IOException();
        await CheckMachine();
        Require(PcState.Text.StartsWith("Could not check") && PcFactsList.Children.Count==0,"failure");
        readPc = realPc;
        listAdapters = async token => { await Task.Delay(-1,token); return []; };
        var pending = CheckMachine();
        Stop();
        await pending;
        Require(PcState.Text.StartsWith("Check cancelled") && PcFactsList.Children.Count==0,"cancel");
        at("real PC check in a child process");
        listAdapters = realAdapters;
        await CheckMachine();
        Require(history[0].Outcome=="Completed" && !Facts().Contains("Could not check") && !Facts().Contains("Basic Render"),"real check");
        await Capture("this-pc-real");
    }

    async Task CheckPictures(Action<string> at)
    {
        at("own picture");
        Go(3);
        var (realPick,realPaste) = (pickPicture,pastePicture);
        var file = Path.Combine(AppContext.BaseDirectory,$"picture-{Guid.NewGuid():N}.img");
        try
        {
            Require(!OwnChoice.IsEnabled,"no picture yet");
            pickPicture = () => Task.FromResult<string?>(null);
            await UsePicture(false);
            Require(Status.Text.StartsWith("No picture chosen") && Choice.SelectedIndex==0,"picker closed");
            // Wide: a red middle square between blue sides, with a see-through strip at the top.
            await File.WriteAllBytesAsync(file,await Encode(BitmapEncoder.PngEncoderId,600,300,(x,y)=>y<30 ? 0 : x is >=150 and <450 ? 0xFFFF0000 : 0xFF0000FF));
            var original = await File.ReadAllBytesAsync(file);
            pickPicture = () => Task.FromResult<string?>(file);
            await UsePicture(false);
            Require(Choice.SelectedIndex==2 && OwnChoice.IsEnabled && shown.Length==224*224*3,"loaded");
            Require(Pixel(5,112)==(255,0,0) && Pixel(218,112)==(255,0,0) && Pixel(112,5)==(255,255,255),"middle square on white");
            Require(AutomationProperties.GetName(Preview).Contains("your picture") && Pixels.Text.Contains("predominantly red"),"description");
            var after = await File.ReadAllBytesAsync(file);
            Require(original.SequenceEqual(after) && !history[0].Detail.Contains("picture-"),"original unchanged");
            await Capture("own-picture");
            await CheckNarrow("own-picture-narrow",3);
            var kept = shown;
            foreach (var (name,bytes,message) in new[]{
                ("unreadable picture",System.Text.Encoding.ASCII.GetBytes("not a picture"),"could not read"),
                ("cut-off picture",original[..(original.Length/2)],""),
                ("thin picture",await Encode(BitmapEncoder.PngEncoderId,900,4,(_,_)=>0xFF00FF00),"too long and thin"),
                ("huge picture",BlackBitmap(8000,8000),"60 million"),
                ("large file",new byte[(25<<20)+1],"25 MB")})
            {
                at(name);
                await File.WriteAllBytesAsync(file,bytes);
                await UsePicture(false);
                // Windows may recover part of a cut-off picture. A failure must still keep the last one.
                if (message.Length==0) { Require(history[0].Outcome=="Completed" || shown==kept,name); kept = shown; continue; }
                Require(Status.Text.Contains(message) && history[0].Outcome=="Failed" && shown==kept,name);
                if (name=="unreadable picture") await Capture("own-picture-failed");
            }
            at("missing picture");
            File.Delete(file);
            await UsePicture(false);
            Require(Status.Text.StartsWith("Could not open that file") && shown==kept,"missing");
            pickPicture = () => throw new InvalidOperationException();
            await UsePicture(false);
            Require(Status.Text.Contains("Paste picture") && PickPicture.IsEnabled,"picker failure");
            at("pasted and rotated picture");
            pastePicture = () => Task.FromResult<Stream?>(null);
            await UsePicture(true);
            Require(Status.Text.StartsWith("No picture on the clipboard"),"empty clipboard");
            // Stored with red on top. The camera's rotation puts it on the right.
            var turned = await Encode(BitmapEncoder.JpegEncoderId,300,400,(_,y)=>y<200 ? 0xFFFF0000 : 0xFF0000FF,6);
            pastePicture = () => Task.FromResult<Stream?>(new MemoryStream(turned));
            await UsePicture(true);
            Require(Pixel(20,112).B>200 && Pixel(204,112).R>200,"rotation");
            at("cancelled picture");
            kept = shown;
            var late = new TaskCompletionSource<Stream?>();
            pastePicture = () => late.Task;
            var pending = UsePicture(true);
            Stop(); late.SetResult(new MemoryStream(original));
            await pending;
            Require(shown==kept && history[0].Outcome=="Cancelled","cancel");
            ClearSession();
            Require(ownPicture==null && !OwnChoice.IsEnabled && Choice.SelectedIndex==0,"cleared");
        }
        finally { (pickPicture,pastePicture) = (realPick,realPaste); File.Delete(file); }

        (byte R,byte G,byte B) Pixel(int x,int y) { int i=(y*224+x)*3; return (shown[i],shown[i+1],shown[i+2]); }
    }

    static async Task<byte[]> Encode(Guid codec,int width,int height,Func<int,int,uint> color,ushort rotation=1)
    {
        var data = new byte[width*height*4];
        for (int y=0,i=0; y<height; y++) for (int x=0; x<width; x++,i+=4) BitConverter.TryWriteBytes(data.AsSpan(i),color(x,y));
        using var memory = new MemoryStream();
        using var stream = memory.AsRandomAccessStream();
        var encoder = await BitmapEncoder.CreateAsync(codec,stream);
        encoder.SetPixelData(BitmapPixelFormat.Bgra8,codec==BitmapEncoder.JpegEncoderId ? BitmapAlphaMode.Ignore : BitmapAlphaMode.Straight,(uint)width,(uint)height,96,96,data);
        if (rotation!=1) await encoder.BitmapProperties.SetPropertiesAsync(new BitmapPropertySet {
            ["System.Photo.Orientation"]=new BitmapTypedValue(rotation,Windows.Foundation.PropertyType.UInt16) });
        await encoder.FlushAsync();
        return memory.ToArray();
    }

    // One bit per pixel keeps the file small while the picture is far too big to decode.
    static byte[] BlackBitmap(int width,int height)
    {
        int row = (width+31)/32*4;
        var data = new byte[62+row*height];
        "BM"u8.CopyTo(data);
        foreach (var (offset,value) in new[]{(2,data.Length),(10,62),(14,40),(18,width),(22,height),(26,1|1<<16),(34,row*height),(46,2),(58,0xFFFFFF)})
            BitConverter.TryWriteBytes(data.AsSpan(offset),value);
        return data;
    }

    async Task CheckFoundryPages(Action<string> at)
    {
        var real = (askFoundry,foundryInstalled,openFolder,freeSpace);
        var root = Path.Combine(AppContext.BaseDirectory,$"smoke-models-{Guid.NewGuid():N}");
        const string Good = "tiny-text-generic-cpu:1", Long = "a-very-long-model-name-with-many-parts-and-no-spaces-instruct-generic-cpu:12";
        var requests = new List<FoundryRequest>();
        try
        {
            foreach (var (folder,name) in new[]{("tiny-1/v1",$$"""{"Name":"{{Good}}"}"""),("long-12/v12",$$"""{"Name":"{{Long}}"}"""),
                ("broken-1/v1","{"),("unsafe-1/v1","""{"Name":"../escape"}""")})
            {
                var path = Directory.CreateDirectory(Path.Combine(root,"Microsoft",folder)).FullName;
                File.WriteAllText(Path.Combine(path,"inference_model.json"),name);
                File.WriteAllBytes(Path.Combine(path,"model.onnx"),new byte[3<<20]);
            }
            at("Foundry Local not built in");
            foundryInstalled = false;
            ForgetModels();
            Go(9);
            Require(FoundryHint.Text==FoundryMissing && !FoundryRun.IsEnabled && !LookUp.IsEnabled && CandidateInfo.Text==FoundryMissing,"missing worker");
            foundryInstalled = true;
            askFoundry = (_,_,_,_) => throw new InvalidOperationException("unexpected request");
            openFolder = _ => { };
            freeSpace = _ => 100L<<30;
            ForgetModels();

            at("Foundry Local empty states");
            Require(FoundryState.Text.StartsWith("Not looked") && FoundryHint.Text.StartsWith("Find your models") && !FoundryModel.IsEnabled,"not looked");
            await Capture("foundry-empty");
            FoundryFolder.Text = "models";
            await Task.Delay(200);
            await ListSaved();
            Require(FoundryState.Text.StartsWith("Enter the full folder") && StorageState.Text==FoundryState.Text,"relative folder");
            FoundryFolder.Text = Path.Combine(root,"none");
            Require(StorageFolder.Text==FoundryFolder.Text,"one folder on both pages");
            await Task.Delay(200);
            await ListSaved();
            Require(FoundryState.Text.StartsWith("No Foundry Local models") && !FoundryRun.IsEnabled,"no models");
            FoundryFolder.Text = root;
            await Task.Delay(200);
            await Press(FindModels);
            await Settle();
            Require(FoundryState.Text=="Found 2 models." && FoundryModel.Items.Count==2 && FoundryHint.Text.StartsWith("Add some text"),"found");
            FoundryModel.SelectedItem = Good;

            at("summary with a fake model");
            await Press(FoundrySample);
            // A busy PC can deliver the text change late.
            for (int i=0; i<50 && !FoundryRun.IsEnabled; i++) await Task.Delay(100);
            Require(FoundryRun.IsEnabled && FoundryText.Text==FoundrySampleText,"sample");
            bool drafted = false;
            askFoundry = async (request,progress,_,token) => {
                requests.Add(request);
                progress(new() { Draft="Tulips " });
                await Task.Delay(700,token);
                drafted = FoundryDraft.Text.StartsWith("Draft, not finished") && FoundryDraft.Text.EndsWith("Tulips ");
                return new() { Done=true, Text="Tulips, no roses. Caf\u00e9 na\u00efve \u2713" };
            };
            var running = RunFoundry();
            Require(Cancel.Visibility==Visibility.Visible && FoundryDraft.Text.StartsWith("Starting"),"busy");
            await Capture("foundry-busy");
            await running;
            Require(drafted,"draft shown");
            Require(requests.Single() is { Action: "answer", Model: Good, Text: "", History.Length: 0 } sent && string.Concat(sent.Parts)==FoundrySampleText && sent.Cache==root,"request");
            Require(FoundryAnswer.Text.Contains("Caf\u00e9 na\u00efve \u2713") && FoundryDraft.Text=="" && FoundryText.Text==FoundrySampleText,"answer");
            Require(FoundryAnswer.Text.Contains("\u2022 We will not order roses.") && !FoundryAnswer.Text.Contains("\u2022 Mira"),"sentences to check");
            Require(history[0].Detail.Contains("Summary") && !history[0].Detail.Contains("ulips"),"private history");
            await Capture("foundry");
            await CheckNarrow("foundry-narrow",9);

            foreach (var (name,answer,outcome,message) in new (string,Func<CancellationToken,Task<FoundryReply>>,string,string)[]{
                ("cut-off answer",_=>Task.FromResult(new FoundryReply { Done=true, Error="cut-off" }),"Token cap reached","discarded"),
                ("empty answer",_=>Task.FromResult(new FoundryReply { Done=true, Text=" " }),"Failed","without an answer"),
                ("model not saved",_=>Task.FromResult(new FoundryReply { Done=true, Error="not-saved" }),"Failed","not fully saved"),
                ("worker crash",_=>throw new InvalidDataException(),"Failed","stopped unexpectedly"),
                ("worker timeout",_=>throw new OperationCanceledException(),"Timed out","15 minutes")})
            {
                at(name);
                var before = FoundryAnswer.Text;
                askFoundry = (_,progress,_,token) => { progress(new() { Draft="Roses are ordered" }); return answer(token); };
                await RunFoundry();
                await Task.Delay(50);
                Require(history[0].Outcome==outcome && FoundryDraft.Text.Contains(message) && Status.Text==FoundryDraft.Text,name);
                Require(FoundryAnswer.Text==before && FoundryText.Text==FoundrySampleText && FoundryRun.IsEnabled,"nothing kept");
                if (name=="cut-off answer") await Capture("foundry-cut-off");
            }
            Go(5);
            Require(Advice.Text.StartsWith("Return to that page"),"advice");
            Go(9);

            at("text in small parts");
            Require(string.Join('|',Foundry.ToCheck("Water the roses. Do not water the ferns. Don\u2019t wait!\nCall if it rains. Notes follow. Nothing else"))==
                "Do not water the ferns.|Don\u2019t wait!|Call if it rains.|Nothing else","conditions and negatives");
            Require(Foundry.Changed("If the council pays half, we replace the fence.","Council pays half. Fence replaced.").Length==1 &&
                Foundry.Changed("Do not water the ferns.","Water the ferns.").Length==1 && Foundry.Changed("Do not water the ferns.","The ferns must not be watered.").Length==0,"possible changes");
            var lines = string.Join(" ",Enumerable.Range(1,40).Select(i=>$"Do not water bed number {i} before noon."));
            var split = Foundry.Split(lines)!;
            Require(split.Length>2 && split.All(p=>p.Length<=FoundryLimits.PartCharacters && p.EndsWith('.')) && string.Join(" ",split)==lines,"whole sentences");
            await Type(lines);
            requests.Clear();
            askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Error="cut-off" }); };
            var untouched = FoundryAnswer.Text;
            await RunFoundry();
            Require(requests.Single().Parts.Length==split.Length && FoundryAnswer.Text==untouched,"one failed part means no result");
            await Type(new string('x',FoundryLimits.PartCharacters+1));
            await RunFoundry();
            Require(requests.Count==1 && FoundryDraft.Text.StartsWith("One sentence is longer"),"long sentence");
            await Type(FoundrySampleText);

            at("cancelled answer");
            Action<FoundryReply>? late = null;
            askFoundry = async (_,progress,_,token) => { late = progress; await Task.Delay(-1,token); return new(); };
            running = RunFoundry();
            await Task.Delay(100);
            Require(Focused(Cancel),"cancel has focus");
            await Press(Cancel);
            await running;
            late!(new() { Draft="Late" });
            await Task.Delay(50);
            Require(FoundryDraft.Text.StartsWith("Cancelled") && !FoundryDraft.Text.Contains("Late") && FoundryText.Text==FoundrySampleText,"cancel");
            await Capture("foundry-cancelled");

            at("chat with earlier turns");
            FoundryGoal.SelectedIndex = 1;
            Require((string)FoundryRun.Content=="Send message" && (string)FoundryText.Header=="Message","chat labels");
            requests.Clear();
            askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Text=$"Reply {requests.Count}" }); };
            async Task Send(string text) { await Type(text); await RunFoundry(); }
            for (int i=1; i<=5; i++) await Send($"Question {i}");
            Require(FoundryText.Text=="" && requests[0].History.Length==0 &&
                string.Join('|',requests[4].History)=="Question 2|Reply 2|Question 3|Reply 3|Question 4|Reply 4","history order");
            await Send(new string('x',FoundryLimits.Characters-20));
            Require(string.Join('|',requests[5].History)=="Question 5|Reply 5","history limit");

            at("clear answers");
            await Type("Draft");
            await Press(ClearFoundry);
            Require(Focused(KeepFoundry),"keep first");
            await Capture("foundry-confirm");
            await Press(KeepFoundry);
            Require(FoundryAnswer.Text.Contains("Reply 5") && FoundryText.Text=="Draft","kept");
            await Press(ClearFoundry);
            await Press(ConfirmFoundry);
            await Task.Delay(200);
            Require(foundryLog.Count==0 && foundryTurns.Count==0 && FoundryText.Text=="" && !ClearFoundry.IsEnabled,"cleared");

            await CheckStorage(at,root,Good,Long,requests);

            at("Foundry Local in manual mode");
            await Type("Hello");
            Manual.IsOn = true;
            Require(!FoundryRun.IsEnabled && !LookUp.IsEnabled && !GetModel.IsEnabled && FoundryHint.Text.StartsWith("Manual"),"manual mode");
            Manual.IsOn = false;
            Require(FoundryRun.IsEnabled && LookUp.IsEnabled,"manual mode off");
        }
        finally
        {
            (askFoundry,foundryInstalled,openFolder,freeSpace) = real;
            if (Directory.Exists(root)) Directory.Delete(root,true);
        }
    }

    async Task CheckStorage(Action<string> at,string root,string good,string longName,List<FoundryRequest> requests)
    {
        at("Model storage empty state");
        ForgetModels();
        Go(10);
        Require(StorageState.Text.StartsWith("Not looked") && SavedRows.Children.Count==0 && !Candidate.IsEnabled && !GetModel.IsEnabled,"empty");
        await Capture("storage-empty");
        at("Model storage list");
        await Press(ListModels);
        await Settle();
        string Row(string name) => SavedRows.Children.Select(AutomationProperties.GetName).Single(n=>n.StartsWith(name));
        Require(Row(good).Contains("3 MB on disk") && Row(good).Contains("not looked up yet"),"saved rows");
        string? opened = null;
        openFolder = path => opened = path;
        var row = (StackPanel)((Border)SavedRows.Children.First(r=>AutomationProperties.GetName(r).StartsWith(good))).Child;
        await Press(row.Children.OfType<Button>().Single());
        Require(opened==Path.Combine(root,"Microsoft","tiny-1","v1"),"open folder");

        at("catalog failure");
        askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true, Models=[] });
        await LookUpDetails();
        Require(StorageState.Text.Contains("could not be reached") && Row(good).Contains("not looked up yet"),"offline");
        await Capture("storage-offline");
        at("catalog cancel");
        askFoundry = async (_,_,_,token) => { await Task.Delay(-1,token); return new(); };
        var pending = LookUpDetails();
        Stop();
        await pending;
        Require(StorageState.Text.StartsWith("Lookup cancelled") && SavedRows.Children.Count>=2,"cancel");

        at("catalog details");
        const string New = "new-text-generic-cpu:2", Big = "big-text-generic-cpu:1", NoTerms = "no-terms-generic-cpu:1";
        askFoundry = (request,_,_,_) => { requests.Add(request); return Task.FromResult(new FoundryReply { Done=true, Models=[
            new(good,"chat-completion","apache-2.0","Terms at <https://example.com/license>.",3,true,"CPU"),
            new(New,"chat-completion","MIT","",2048,false,"CPU"), new(Big,"chat-completion","MIT","",95000,false,"CPU"),
            new(NoTerms,"chat-completion","","",900,false,"CPU"), new("gpu-text:1","chat-completion","MIT","",100,false,"GPU"),
            new("speech:1","automatic-speech-recognition","MIT","",100,false,"CPU"), new("../bad","chat-completion","MIT","",1,false,"CPU")] }); };
        requests.Clear();
        await LookUpDetails();
        Require(requests.Single().Action=="catalog" && Row(good).Contains("apache-2.0") && Row(good).Contains("Download size: 3 MB") && Row(longName).Contains("not in the current catalog"),"details");
        Require(string.Join('|',candidates.Select(c=>c.Id))==$"{NoTerms}|{New}|{Big}" && !GetModel.IsEnabled,"candidates");
        Candidate.SelectedIndex = 0;
        Require(CandidateInfo.Text.Contains("will not download") && !GetModel.IsEnabled,"no license");
        Candidate.SelectedIndex = 2;
        Require(CandidateInfo.Text.Contains("Not enough free space") && !GetModel.IsEnabled,"no space");
        Candidate.SelectedIndex = 1;
        Require(CandidateInfo.Text.Contains("2 GB") && CandidateInfo.Text.Contains("MIT") && GetModel.IsEnabled,"size and license");
        await Capture("storage-models");

        at("download needs confirmation");
        requests.Clear();
        await Press(GetModel);
        Require(Focused(KeepDownload) && DownloadQuestion.Text.Contains("2 GB") && DownloadQuestion.Text.Contains("MIT") && DownloadQuestion.Text.Contains(root),"question");
        await Task.Delay(100);
        KeepDownload.StartBringIntoView();
        await Capture("storage-confirm");
        await CheckNarrow("storage-narrow",10,DownloadPrompt);
        await Press(KeepDownload);
        Require(requests.Count==0 && DownloadPrompt.Visibility==Visibility.Collapsed && Focused(GetModel),"declined");
        await Press(GetModel);
        Candidate.SelectedIndex = 0;
        await Press(ConfirmDownload);
        Require(requests.Count==0 && DownloadPrompt.Visibility==Visibility.Collapsed,"changed choice");
        Candidate.SelectedIndex = 1;
        await Press(GetModel);
        Go(9); Go(10);
        await Press(ConfirmDownload);
        Require(requests.Count==0,"left the page");

        at("fake download, cancelled");
        askFoundry = async (request,progress,_,token) => { requests.Add(request); progress(new() { Percent=41.6 }); await Task.Delay(-1,token); return new(); };
        await Press(GetModel);
        await Press(ConfirmDownload);
        await Task.Delay(100);
        Require(CandidateInfo.Text.EndsWith("42%") && requests.Single() is { Action: "download", Model: New, ApprovedMb: 2048, ApprovedLicense: "MIT" },"progress");
        await Capture("storage-downloading");
        Stop();
        await Settle();
        Require(CandidateInfo.Text.StartsWith("Download cancelled") && GetModel.IsEnabled,"download cancel");
        at("fake download, changed terms");
        askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true, Error="changed" });
        await Press(GetModel); await Press(ConfirmDownload); await Settle();
        Require(CandidateInfo.Text.Contains("Nothing was downloaded"),"changed terms");
        at("fake download, finished");
        askFoundry = (_,_,_,_) => Task.FromResult(new FoundryReply { Done=true });
        await Press(GetModel); await Press(ConfirmDownload); await Settle();
        Require(CandidateInfo.Text.StartsWith($"{New} is ready") && candidates.All(c=>c.Id!=New) && Row(good).Contains("apache-2.0"),"finished");
        openFolder = _ => throw new IOException();
        row = (StackPanel)((Border)SavedRows.Children[0]).Child;
        await Press(row.Children.OfType<Button>().Single());
        Require(Status.Text.StartsWith("Could not open the folder"),"folder gone");
    }

    async Task CheckMyModels(Action<string> at)
    {
        var real = (modelFolders,openFolder,copyText,foundryInstalled);
        var root = Path.Combine(AppContext.BaseDirectory,$"smoke-my-models-{Guid.NewGuid():N}");
        string At(params string[] parts) { var path = Path.Combine([root,.. parts]); Directory.CreateDirectory(Path.GetDirectoryName(path)!); return path; }
        // A valid header with no settings, then filler.
        byte[] Gguf(byte fill,int size=2<<20) { var data = new byte[size]; Array.Fill(data,fill,24,size-24); "GGUF"u8.CopyTo(data); data[4]=3; return data; }
        IEnumerable<Border> Cards() => MyModelRows.Children.OfType<Border>();
        StackPanel Row(string name) => (StackPanel)Cards().Single(c=>AutomationProperties.GetName(c).StartsWith(name+".")).Child;
        async Task StepsShown(StackPanel row) { for (int i=0; i<100 && row.Children.OfType<StackPanel>().Count()<2; i++) await Task.Delay(20); await Task.Delay(100); }
        Button Action(StackPanel row,int index) => (Button)row.Children.OfType<StackPanel>().First().Children[index];
        try
        {
            at("My models empty state");
            ModelFolder[] folders = [new(ModelScan.Foundry,Path.Combine(root,"foundry")),new(ModelScan.LmStudio,Path.Combine(root,"lm")),
                new(ModelScan.Ollama,Path.Combine(root,"ollama")),new(ModelScan.HuggingFace,Path.Combine(root,"hub"))];
            modelFolders = () => folders;
            ResetMyModels();
            Go(12);
            Require(MyModelsState.Text.StartsWith("Not looked") && !ScanCopies.IsEnabled && MyModelRows.Children.Count==0 && AppFilter.Visibility==Visibility.Collapsed,"empty");
            await Capture("my-models-empty");
            await Press(ScanModels);
            await Settle();
            Require(MyModelsState.Text.StartsWith("No models found") && MyModelsNote.Text.Contains("Foundry Local, LM Studio, Ollama, Hugging Face"),"no apps");

            at("My models list");
            const string Tiny = "tiny-text-generic-cpu:1", Long = "A-very-long-model-name-with-many-parts-and-no-spaces-Instruct-Q4_K_M";
            File.WriteAllText(At("foundry","Microsoft","tiny-1","v1","inference_model.json"),$$"""{"Name":"{{Tiny}}"}""");
            File.WriteAllBytes(At("foundry","Microsoft","tiny-1","v1","model.onnx"),new byte[3<<20]);
            File.WriteAllBytes(At("lm","maker","One",Long+".gguf"),Gguf(1));
            File.WriteAllBytes(At("lm","maker","Two","Other.gguf"),Gguf(2));
            File.WriteAllText(At("lm","maker","Bad","Broken.gguf"),"not a model");
            File.WriteAllBytes(At("hub","models--org--copy","snapshots","11111111","copy.gguf"),Gguf(1));
            File.WriteAllBytes(At("hub","models--org--tensors","snapshots","22222222","model.safetensors"),new byte[5000]);
            File.WriteAllText(At("ollama","manifests","registry.ollama.ai","library","far","cloud"),"""{"schemaVersion":2,"layers":[]}""");
            await Press(ScanModels);
            await Settle();
            Require(MyModelsState.Text.StartsWith("7 models") && Cards().Count()==7 && ScanCopies.IsEnabled && AppFilter.Items.Count==5,"list");
            Require(!Cards().Any(c=>AutomationProperties.GetName(c).Contains(root)) && !history[0].Detail.Contains("tiny"),"no paths or names in history");
            Require(AutomationProperties.GetName(Cards().Single(c=>AutomationProperties.GetName(c).StartsWith("Broken"))).Contains("could not be read"),"broken file");
            Require(Row("far:cloud").Children.OfType<StackPanel>().First().Children.Count==1,"online model has no folder");
            await Capture("my-models");
            string? opened = null;
            openFolder = path => opened = path;
            await Press(Action(Row("Other"),1));
            Require(opened==Path.Combine(root,"lm","maker","Two"),"open folder");
            openFolder = _ => throw new IOException();
            await Press(Action(Row("Other"),1));
            Require(Status.Text.StartsWith("Could not open the folder"),"folder gone");
            AppFilter.SelectedItem = ModelScan.LmStudio;
            Require(Cards().Count()==3,"filter");
            await Task.Delay(300);

            at("My models code");
            var row = Row(Long);
            await Press(Action(row,0));
            await StepsShown(row);
            var steps = row.Children.OfType<StackPanel>().Last();
            var code = steps.Children.OfType<TextBox>().Single();
            var copies = steps.Children.OfType<Button>().ToArray();
            string copiedText = "";
            copyText = text => { copiedText = text; return true; };
            Require(code.Text.Contains("LocalServer(1234)") && (string)Action(row,0).Content=="Hide steps","C#");
            await Press(copies[0]);
            Require(copiedText.Contains("AskAsync(\"NAME\"") && Status.Text=="Code copied.","copy code");
            await Press(copies[1]);
            Require(copiedText.Contains("class LocalServer") && copiedText.Contains("MIT License"),"copy helper");
            steps.StartBringIntoView();
            await Capture("my-models-code");
            await CheckNarrow("my-models-narrow",12,steps);
            steps.Children.OfType<ComboBox>().Single().SelectedIndex = 1;
            await Press(copies[1]);
            Require(code.Text.Contains("local-server.mjs") && copiedText.Contains("export async function ask") && (string)copies[1].Content=="Copy local-server.mjs","JavaScript");
            copyText = _ => throw new InvalidOperationException();
            await Press(copies[0]);
            Require(Status.Text.StartsWith("Could not copy"),"clipboard failure");
            await Press(Action(row,0));
            Require(row.Children.OfType<StackPanel>().Count()==1 && (string)Action(row,0).Content=="Use in my app","hidden again");

            at("My models duplicates");
            await Press(ScanCopies);
            await Settle();
            string Copies() => string.Join("\n",CopyRows.Children.Select(c=>c is TextBlock t ? t.Text : AutomationProperties.GetName(c)));
            Require(Copies().Contains("2 copies of one 2 MB file") && Copies().Contains("LM Studio: "+Long) && Copies().Contains("Hugging Face: org/copy") && !Copies().Contains("Other"),"one group");
            Scroll.ChangeView(null,0,null,true);
            await Capture("my-models-duplicates");
            var pending = FindCopies();
            Stop();
            await pending;
            Require(Copies().StartsWith("Duplicate check cancelled"),"duplicate cancel");
            pending = FindMyModels();
            Stop();
            await pending;
            Require(MyModelsState.Text.StartsWith("Search cancelled") && Cards().Count()==0,"cancel");
            modelFolders = () => throw new IOException();
            await FindMyModels();
            Require(MyModelsState.Text.StartsWith("Could not look") && ScanModels.IsEnabled,"failure");

            at("My models to Foundry Local");
            modelFolders = () => folders;
            FoundryFolder.Text = Path.Combine(root,"foundry");
            await Task.Delay(200);
            await FindMyModels();
            Go(12);
            await Task.Delay(300);
            row = Row(Tiny);
            await Press(Action(row,0));
            await StepsShown(row);
            await Press(row.Children.OfType<StackPanel>().Last().Children.OfType<Button>().Single());
            await Settle();
            Require(Pages.Children[9].Visibility==Visibility.Visible && (string)FoundryModel.SelectedItem==Tiny,"try it");
            FoundryFolder.Text = Path.Combine(root,"none");
            await Task.Delay(200);
            await TryInFoundry(Tiny);
            Require(FoundryState.Text.StartsWith("That model is not in the folder"),"other folder");
            ClearSession();
            Require(scan==null && MyModelRows.Children.Count==0 && MyModelsState.Text.StartsWith("Not looked"),"cleared");
        }
        finally
        {
            (modelFolders,openFolder,copyText,foundryInstalled) = real;
            if (Directory.Exists(root)) Directory.Delete(root,true);
        }
    }

    // Every control needs a name, keyboard focus and room at the narrow size.
    async Task CheckNarrow(string capture,int page,FrameworkElement? show=null)
    {
        AppWindow.Resize(new Windows.Graphics.SizeInt32(480,760));
        await Task.Delay(400);
        show?.StartBringIntoView();
        await Capture(capture);
        double X(FrameworkElement element) => element.TransformToVisual(Nav).TransformPoint(new()).X;
        double left = X(Scroll), right = left+Scroll.ViewportWidth;
        foreach (var element in Visible(Pages.Children[page]).ToArray())
        {
            if (element is TextBlock or Control) Require(X(element)>=left-1 && X(element)+element.ActualWidth<=right+1,$"{capture}: {element.GetType().Name} {element.Name} is outside the page");
            if (element is not (Button or ComboBox or TextBox)) continue;
            var name = FrameworkElementAutomationPeer.CreatePeerForElement(element).GetName();
            Require(!string.IsNullOrWhiteSpace(name),$"{capture}: {element.Name} has no name");
            if (((Control)element).IsEnabled) Require(((Control)element).Focus(FocusState.Keyboard),$"{capture}: {name} cannot take focus");
        }
        AppWindow.Resize(new Windows.Graphics.SizeInt32(1100,810));
        await Task.Delay(400);

        static IEnumerable<FrameworkElement> Visible(DependencyObject at)
        {
            if (at is not FrameworkElement { Visibility: Visibility.Visible } element) yield break;
            if (element.ActualWidth>0) yield return element;
            // Parts inside a control are the control's own business.
            if (element is Button or ComboBox or TextBox) yield break;
            for (int i=0; i<VisualTreeHelper.GetChildrenCount(at); i++)
                foreach (var child in Visible(VisualTreeHelper.GetChild(at,i))) yield return child;
        }
    }

    // The unzipped copy has no scripts or sources beside it.
    async Task CheckPackaged(Action<string> at)
    {
        at("bundled .NET");
        Require(typeof(object).Assembly.Location.StartsWith(AppContext.BaseDirectory,StringComparison.OrdinalIgnoreCase),"uses its own .NET");
        at("packaged buttons");
        Require(!Send.IsEnabled && !Rank.IsEnabled && !Classify.IsEnabled && !Describe.IsEnabled && !Compare.IsEnabled && !VerifyFiles.IsEnabled,"script models are off");
        Manual.IsOn = true; Manual.IsOn = false;
        Require(!Send.IsEnabled && !VerifyFiles.IsEnabled,"still off after manual mode");
        foreach (var page in new[]{1,2,3,4,8}) { Go(page); Require(PackagedNote.Visibility==Visibility.Visible,"note"); }
        Go(4);
        Require(Recovery.Text.StartsWith("This copy has no scripts"),"advice");
        await Capture("packaged-models");
        Go(1);
        await Capture("packaged-chat");
        at("packaged tools without a model");
        Prompt.Text = "Meet at the dock. Bring a map.";
        await Respond(false);
        Require(Transcript.Text.EndsWith("Meet at the dock."),"first sentence");
        Go(2);
        LoadSample();
        await Search(false);
        Require(Citations.Text.Contains("08:30"),"keywords");
        Go(7);
        Require(Guide.Text.Contains("IProvider") && PackagedNote.Visibility==Visibility.Collapsed,"guide");
        ClearSession();
    }

    // Opt-in: both real vision models with a picture file from this PC.
    async Task CheckRealPicture(Action<string> at,string file)
    {
        at("real picture");
        Go(3);
        var realPick = pickPicture;
        try
        {
            pickPicture = () => Task.FromResult<string?>(file);
            await UsePicture(false);
            Require(Choice.SelectedIndex==2,$"picture: {Status.Text}");
            var results = new List<string>();
            foreach (var caption in new[]{false,true})
            {
                at(caption ? "real picture caption" : "real picture labels");
                await Analyze(caption);
                Require(history[0].Outcome=="Completed",$"picture: {Status.Text}");
                results.Add(VisionResult.Text);
            }
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"picture-real.txt"),string.Join("\n",results));
            await Capture("picture-real");
        }
        finally { pickPicture = realPick; }
        ClearSession();
    }

    // Opt-in: the real worker with a model that is already saved. Never downloads.
    async Task CheckRealFoundry(Action<string> at,string folder,string model)
    {
        at("real Foundry Local list");
        Go(9);
        FoundryFolder.Text = folder;
            await Task.Delay(200);
        await ListSaved();
        Require(FoundryModel.Items.Contains(model),"model is saved");
        FoundryModel.SelectedItem = model;
        async Task Ask(string text) { await Type(text); await RunFoundry(); }
        at("real Foundry Local cancel");
        var pending = Ask(FoundrySampleText);
        await Task.Delay(3000);
        Require(active!=null,"still running");
        Stop();
        await pending;
        Require(FoundryDraft.Text.StartsWith("Cancelled"),"cancel");
        at("real Foundry Local summary");
        await Ask(FoundrySampleText);
        Require(history[0].Outcome=="Completed",$"summary: {FoundryDraft.Text}");
        Require(FoundryAnswer.Text.Contains("\u2022 We will not order roses."),"sentences to check");
        await Capture("foundry-real");
        at("real summary in parts");
        await Ask("The allotment meeting is on Saturday at 10. Water the tomatoes every evening. Do not water the ferns. Priya has the shed key until Thursday. "+
            "The compost delivery moved from Monday to Wednesday. If it rains on Friday, cancel the bonfire. Leo will repaint the gate in green, not blue. "+
            "Nobody may use the front hose until the leak is fixed. The seed order costs 42 pounds and Amal has already paid it. Never leave the back gate unlocked. "+
            "The spare gloves are in the red box. Unless the council objects, the new path opens on 14 May. Bring your own mug to the meeting. The bees are moving to plot nine next week.");
        Require(history[0].Outcome=="Completed" && FoundryAnswer.Text.Contains("\u2022 Do not water the ferns."),$"parts: {FoundryDraft.Text}");
        await Capture("foundry-real-parts");
        at("real Foundry Local chat");
        FoundryGoal.SelectedIndex = 1;
        await Ask("My stall number is 47. Reply with one short sentence.");
        Require(history[0].Outcome=="Completed",$"chat: {FoundryDraft.Text}");
        await Ask("What is my stall number? Reply with the number only.");
        Require(history[0].Outcome=="Completed" && foundryTurns[0].Reply.Contains("47"),$"chat: {FoundryDraft.Text}");
        File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"foundry-real.txt"),FoundryAnswer.Text);
        at("real model details");
        Go(10);
        await LookUpDetails();
        Require(history[0].Outcome=="Completed" && catalogEntries.Any(e=>e.Id==model && e.Cached && e.License.Length>0),"details");
        await Capture("storage-real");
        ClearSession();
    }
}
