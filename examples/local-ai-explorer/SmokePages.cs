using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Windows.Graphics.Imaging;

namespace Desk;

// Checks for pictures, the scripts in the source code and, only when asked for by name, real models.
public sealed partial class Shell
{
    async Task CheckPictures(Action<string> at)
    {
        at("drawings");
        Go(ExamplesItem,1);
        Require(AutomationProperties.GetName(Preview).Contains("3:00") && OwnChoice.Visibility==Visibility.Collapsed,"clock");
        await Capture("pictures");
        Choice.SelectedItem = Choice.Items[1];
        Require(AutomationProperties.GetName(Preview).Contains("STOP sign"),"sign");
        at("picture labels");
        ShowLabels("MobileNet",[("n03196217 digital clock, a label with an unusually long description",61.2),("n04548280 wall clock",20),("n1 a",9),("n2 b",5),("n3 c",1)]);
        Require(Words(VisionResult).Contains("wall clock") && !Words(VisionResult).Contains("n04548280"),"labels");
        await CheckNarrow("pictures-narrow",PicturesPage);
        Choice.SelectedItem = Choice.Items[0];
        Require(Words(VisionResult)==PictureEmpty,"a new picture clears the old result");

        at("own picture");
        var (realPick,realPaste) = (pickPicture,pastePicture);
        var file = Path.Combine(AppContext.BaseDirectory,$"picture-{Guid.NewGuid():N}.img");
        try
        {
            pickPicture = () => Task.FromResult<string?>(null);
            await UsePicture(false);
            Require(Choice.SelectedItem==Choice.Items[0] && ownPicture==null,"picker closed");
            // Wide: a red middle square between blue sides, with a see-through strip at the top.
            await File.WriteAllBytesAsync(file,await Encode(BitmapEncoder.PngEncoderId,600,300,(x,y)=>y<30 ? 0 : x is >=150 and <450 ? 0xFFFF0000 : 0xFF0000FF));
            var original = await File.ReadAllBytesAsync(file);
            pickPicture = () => Task.FromResult<string?>(file);
            await UsePicture(false);
            Require(Choice.SelectedItem==OwnChoice && OwnChoice.Visibility==Visibility.Visible && shown.Length==224*224*3,"loaded");
            Require(Pixel(5,112)==(255,0,0) && Pixel(218,112)==(255,0,0) && Pixel(112,5)==(255,255,255),"middle square on white");
            var after = await File.ReadAllBytesAsync(file);
            Require(AutomationProperties.GetName(Preview).Contains("your picture") && original.SequenceEqual(after),"original unchanged");
            await Capture("own-picture");
            var kept = shown;
            foreach (var (name,bytes,message) in new[]{
                ("unreadable picture",Encoding.ASCII.GetBytes("not a picture"),"could not read"),
                ("cut-off picture",original[..(original.Length/2)],""),
                ("thin picture",await Encode(BitmapEncoder.PngEncoderId,900,4,(_,_)=>0xFF00FF00),"too long and thin"),
                ("huge picture",BlackBitmap(8000,8000),"60 million"),
                ("large file",new byte[(25<<20)+1],"25 MB")})
            {
                at(name);
                HideStatus();
                await File.WriteAllBytesAsync(file,bytes);
                await UsePicture(false);
                // Windows may recover part of a cut-off picture. A failure must still keep the last one.
                if (message.Length==0) { Require(Status.Text.Length==0 || shown==kept,name); kept = shown; continue; }
                Require(Status.Text.Contains(message) && shown==kept,name);
                if (name=="unreadable picture") await Capture("own-picture-failed");
            }
            at("missing picture");
            File.Delete(file);
            await UsePicture(false);
            Require(Status.Text.StartsWith("Could not open that file") && shown==kept,"missing");
            pickPicture = () => throw new InvalidOperationException();
            await UsePicture(false);
            Require(Status.Text.Contains("choose Paste") && PickPicture.IsEnabled,"picker failure");
            at("pasted and rotated picture");
            pastePicture = () => Task.FromResult<Stream?>(null);
            await UsePicture(true);
            Require(Status.Text.StartsWith("There is no picture on the clipboard"),"empty clipboard");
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
            Stop();
            late.SetResult(new MemoryStream(original));
            await pending;
            Require(shown==kept && Status.Text.StartsWith("Cancelled"),"cancel");
            ClearSession();
            Require(ownPicture==null && OwnChoice.Visibility==Visibility.Collapsed && Choice.SelectedItem==Choice.Items[0],"cleared");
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

    async Task CheckScripts(Action<string> at)
    {
        var scratch = Path.GetFullPath(".local",Layout.Root);
        string[] Folders() => Directory.Exists(scratch) ? [.. Directory.GetDirectories(scratch,"run-*").Order()] : [];
        var before = Folders();
        at("failed worker leaves nothing behind");
        bool failed = false;
        try { await Semantic.Run("scratch-probe.ps1","{}",TimeSpan.FromSeconds(30),default); }
        catch (InvalidDataException) { failed = true; }
        Require(failed && Folders().SequenceEqual(before),"failed worker");
        at("failed example model says why");
        var realScript = runScript;
        try
        {
            Go(ExamplesItem,1);
            runScript = (script,_,_,_) => script=="readiness.ps1" ? Task.FromResult("{\"MobileNet\":\"Missing files\"}") : throw new InvalidDataException();
            await Examine(false);
            Require(Words(VisionResult).StartsWith("MobileNet is not on this PC"),"missing files");
            runScript = (_,_,_,_) => throw new InvalidDataException();
            await Examine(false);
            Require(Words(VisionResult).StartsWith("MobileNet could not run"),"other reason");
            runScript = (_,_,_,_) => throw new ScratchCleanupException();
            await Examine(false);
            Require(CleanupWarning.Visibility==Visibility.Visible,"leftover files are still reported");
        }
        finally { runScript = realScript; CleanupWarning.Visibility = Visibility.Collapsed; }
        ClearSession();
        at("finished worker leaves nothing behind");
        var folder = await WorkerScratch.WithDirectory(path=>{
            Directory.CreateDirectory(path);
            File.WriteAllText(Path.Combine(path,"probe.txt"),"synthetic");
            return Task.FromResult(path);
        });
        Require(!Directory.Exists(folder) && Path.GetDirectoryName(folder)==scratch,"finished worker");
    }

    // Opt-in: the example models. Missing files are reported. Damaged or unreadable files are a failure.
    async Task CheckLocalModels(Action<string> at)
    {
        at("which example models are here");
        var files = JsonSerializer.Deserialize<Dictionary<string,string>>(await Semantic.Run("readiness.ps1","{}",TimeSpan.FromSeconds(60),default))!;
        Require(files.Count==3 && files.Values.All(v=>v.StartsWith("Files verified") || v=="Missing files"),string.Join(", ",files));
        File.WriteAllLines(Path.Combine(AppContext.BaseDirectory,"models-run.txt"),files.Select(f=>$"{f.Key}={(f.Value=="Missing files" ? "missing" : "ran")}"));
        bool Here(string model) => files[model]!="Missing files";
        at("MiniLM");
        Go(ExamplesItem);
        await Type(SearchText,FieldLog);
        await Type(Query,"When does the boat leave?");
        await SearchByMeaning();
        if (Here("MiniLM"))
        {
            Require(runs[0].Outcome=="Completed" && Words(Hits).Split("Similar lines")[1].Contains("08:30"),"same meaning");
            await Capture("search-model");
        }
        else Require(Status.Text.StartsWith("MiniLM is not on this PC"),"says it is missing");
        Go(ExamplesItem,1);
        foreach (var (caption,model) in new[]{(false,"MobileNet"),(true,"ViT-GPT-2")})
        {
            at(model);
            Choice.SelectedItem = Choice.Items[caption ? 1 : 0];
            await Examine(caption);
            if (Here(model)) Require(runs[0].Outcome=="Completed" && (!caption || Words(VisionResult).Contains("stop sign",StringComparison.OrdinalIgnoreCase)),Words(VisionResult));
            else Require(Words(VisionResult).StartsWith($"{model} is not on this PC"),"says it is missing");
            await Capture(caption ? "pictures-caption" : "pictures-labels");
        }
        ClearSession();
    }

    // Opt-in: both real picture models with a picture file from this PC.
    async Task CheckRealPicture(Action<string> at,string file)
    {
        at("real picture");
        Go(ExamplesItem,1);
        var realPick = pickPicture;
        try
        {
            pickPicture = () => Task.FromResult<string?>(file);
            await UsePicture(false);
            Require(Choice.SelectedItem==OwnChoice,Status.Text);
            var results = new List<string>();
            foreach (var caption in new[]{false,true})
            {
                at(caption ? "real picture caption" : "real picture labels");
                await Examine(caption);
                Require(runs[0].Outcome=="Completed",Words(VisionResult));
                results.Add(Words(VisionResult));
            }
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"picture-real.txt"),string.Join("\n\n",results));
            await Capture("picture-real");
        }
        finally { pickPicture = realPick; }
        ClearSession();
    }

    // Opt-in: the real worker with a model that is already saved. Never downloads.
    async Task CheckRealFoundry(Action<string> at,string folder,string model,string? second)
    {
        at("real Foundry Local list");
        Go(TryItem);
        await Type(StorageFolder,folder);
        await FindMyModels();
        chosen = Runnable.FirstOrDefault(m=>m.Name==model) ?? throw new InvalidOperationException("That model is not saved.");
        Refresh();
        at("real Foundry Local cancel");
        await Type(Input,SampleNote);
        var pending = RunSummary();
        await Task.Delay(3000);
        Require(active!=null,"still running");
        Stop();
        await pending;
        Require(First.ResultNote.Text.StartsWith("Cancelled"),"cancel");
        at("real Foundry Local summary");
        await RunSummary();
        Require(runs[0].Outcome=="Completed" && Words(First.Checks).Contains("We will not sell the old tools."),First.ResultNote.Text);
        var answers = new List<string> { First.ResultText.Text };
        await Capture("foundry-real");
        if (second!=null)
        {
            at("real comparison");
            other = Runnable.FirstOrDefault(m=>m.Name==second) ?? throw new InvalidOperationException("The other model is not saved.");
            ShowTry();
            await RunSummary();
            Require(runs[0].Outcome=="Completed" && runs[1].Outcome=="Completed" && Words(Second.Checks).Contains("We will not sell the old tools."),First.ResultNote.Text+Second.ResultNote.Text);
            foreach (var card in new[]{First,Second}) answers.Add($"{card.Who.Text}, {card.ResultFacts.Text}\n{card.ResultText.Text}\n{Words(card.Checks)}");
            await Capture("compare-real");
            other = null;
            ShowTry();
        }
        at("real own instruction");
        if (second!=null) other = Runnable.First(m=>m.Name==second);
        await Press(EditPrompt);
        await Type(Prompt,"List only the tasks in this text, one per line.");
        await RunSummary();
        Require(runs[0].Outcome=="Completed" && First.ResultDone.Visibility==Visibility.Visible && First.ResultTitle.Text=="Answer",First.ResultNote.Text+Second.ResultNote.Text);
        answers.Add($"Own instruction: {First.ResultText.Text}");
        if (second!=null) answers.Add($"Own instruction, other model: {Second.ResultText.Text}");
        await Capture("own-instruction-real");
        other = null;
        await Press(ResetPrompt);
        at("real fields");
        Go(TryItem,2);
        await Type(Fields,SampleFields);
        await Type(Input,SampleOrder);
        if (second!=null) { other = Runnable.First(m=>m.Name==second); ShowTry(); }
        await RunSummary();
        Require(runs[0].Outcome is "Completed" or "Failed" && runs[0].Label.StartsWith("Fields"),"fields ran");
        answers.Add($"Fields: {First.ResultNote.Text}\n{Words(First.Checks)}");
        if (second!=null) answers.Add($"Fields, other model: {Second.ResultNote.Text}\n{Words(Second.Checks)}");
        await Capture("fields-real");
        other = null;
        Go(TryItem);
        at("real summary in parts");
        await Type(Input,"The allotment meeting is on Saturday at 10. Water the tomatoes every evening. Do not water the ferns. Priya has the shed key until Thursday. "+
            "The compost delivery moved from Monday to Wednesday. If it rains on Friday, cancel the bonfire. Leo will repaint the gate in green, not blue. "+
            "Nobody may use the front hose until the leak is fixed. The seed order costs 42 pounds and Amal has already paid it. Never leave the back gate unlocked. "+
            "The spare gloves are in the red box. Unless the council objects, the new path opens on 14 May. Bring your own mug to the meeting. The bees are moving to plot nine next week.");
        await RunSummary();
        Require(runs[0].Outcome=="Completed" && Words(First.Checks).Contains("Do not water the ferns."),First.ResultNote.Text);
        answers.Add(First.ResultText.Text);
        at("real Foundry Local questions");
        Go(TryItem,1);
        await Type(Question,"My stall number is 47. Reply with one short sentence.");
        await SendQuestion();
        Require(runs[0].Outcome=="Completed",AskHint.Text);
        await Type(Question,"What is my stall number? Reply with the number only.");
        await SendQuestion();
        Require(runs[0].Outcome=="Completed" && turns[0].Reply.Contains("47"),AskHint.Text);
        answers.AddRange(turns.Select(t=>t.Reply));
        File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"foundry-real.txt"),string.Join("\n\n",answers));
        await Capture("ask-real");
        at("real model list");
        Go(ModelsItem,1);
        await LookUpDetails();
        Require(catalogEntries.Any(e=>e.Id==model && e.Cached && e.License.Length>0),StorageState.Text);
        await Capture("get-real");
        ClearSession();
    }

    // Answers like Ollama and LM Studio, on a free port of this PC.
    sealed class FakeServer : IDisposable
    {
        readonly HttpListener listener = new();
        public int Port { get; }
        public string[] Names = [];
        public string Reply = "", Finish = "stop";
        public bool Hold;
        // A different reply for some models.
        public readonly Dictionary<string,string> Answers = [];
        public readonly List<string> Bodies = [];

        public FakeServer()
        {
            using (var probe = new TcpListener(IPAddress.Loopback,0)) { probe.Start(); Port = ((IPEndPoint)probe.LocalEndpoint).Port; }
            listener.Prefixes.Add($"http://127.0.0.1:{Port}/");
            listener.Start();
            _ = Task.Run(Serve);
        }

        async Task Serve()
        {
            while (listener.IsListening)
            {
                try
                {
                    var context = await listener.GetContextAsync();
                    object answer;
                    if (context.Request.HttpMethod=="GET") answer = new { data = Names.Select(id=>new { id }) };
                    else
                    {
                        using var reader = new StreamReader(context.Request.InputStream,Encoding.UTF8);
                        var body = await reader.ReadToEndAsync();
                        lock (Bodies) Bodies.Add(body);
                        while (Hold) await Task.Delay(50);
                        using var json = JsonDocument.Parse(body);
                        var model = json.RootElement.GetProperty("model").GetString()!;
                        answer = new { model, choices = new[]{ new { finish_reason = Finish, message = new { content = Answers.GetValueOrDefault(model,Reply) } } } };
                    }
                    context.Response.Close(JsonSerializer.SerializeToUtf8Bytes(answer),false);
                }
                catch (Exception ex) when (ex is HttpListenerException or ObjectDisposedException or InvalidOperationException or IOException) { }
            }
        }

        public void Dispose() => listener.Close();
    }
}
