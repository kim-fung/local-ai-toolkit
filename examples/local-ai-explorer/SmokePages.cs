using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Lait.Integration;
using Microsoft.UI.Xaml;

namespace Desk;

// Checks for temporary folders and, only when asked for by name, real models.
public sealed partial class Shell
{
    async Task CheckScratch(Action<string> at)
    {
        at("failed worker is an error");
        // Reads the request, then ends with a failure code.
        var info = new System.Diagnostics.ProcessStartInfo(Path.Combine(Environment.SystemDirectory,"cmd.exe"),"/d /c set /p request= & exit 9");
        bool refused = false;
        try { await Worker.Communicate(info,"{}",default,o=>Worker.Drain(o,default)); }
        catch (InvalidDataException) { refused = true; }
        Require(refused,"exit code 9");
        foreach (var fail in new[]{true,false})
        {
            at(fail ? "failed worker leaves nothing behind" : "finished worker leaves nothing behind");
            string folder = "";
            bool failed = false;
            try
            {
                await WorkerScratch.WithDirectory(path=>{
                    folder = path;
                    Directory.CreateDirectory(path);
                    File.WriteAllText(Path.Combine(path,"probe.txt"),"synthetic");
                    return fail ? throw new InvalidDataException() : Task.FromResult(path);
                });
            }
            catch (InvalidDataException) { failed = true; }
            Require(failed==fail && Path.GetDirectoryName(folder)==Path.GetFullPath(".local",Layout.Root) && !Directory.Exists(folder),"no folder left");
        }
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
        at("real test with examples");
        await Press(StartTest);
        await Type(Examples,SampleTable);
        await RunSummary();
        foreach (var card in second==null ? new[]{First} : [First,Second])
        {
            Require(card.ResultTitle.Text.Contains("values matched") && card.ResultFacts.Text.Contains("5 of 5 texts"),card.ResultNote.Text);
            answers.Add($"Examples: {card.ResultTitle.Text}\n{card.ResultFacts.Text}\n{Words(card.Checks)}");
        }
        await Capture("examples-real");
        await Press(EndTest);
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

    // Opt-in: a model in the real Ollama or LM Studio. The app must be open with its server on.
    async Task CheckRealServer(Action<string> at,string model,string? second,int port)
    {
        at("real server, find the model");
        ClearSession();
        Go(TryItem);
        await FindMyModels();
        InstalledModel Saved(string name) => Runnable.Where(m=>UsesServer(m) && m.Name==name).ToArray() is [var only] ? only : throw new InvalidOperationException($"{name} is not saved, or saved more than once.");
        chosen = Saved(model);
        Refresh();
        var app = chosen.App;
        await Type(Input,SampleNote);
        var answers = new List<string>();
        if (port!=0) ports[app] = port;
        at("real server, cancel");
        var pending = RunSummary();
        await Task.Delay(300);
        Require(active!=null,"still running");
        Stop();
        await pending;
        Require(First.ResultNote.Text.StartsWith("Cancelled"),"cancel");
        void Keep(string what,SummaryCard card) => answers.Add($"{what}: {(card.ResultDone.Visibility==Visibility.Visible ? $"{card.ResultFacts.Text}\n{card.ResultText.Text}\n{Words(card.Checks)}" : card.ResultNote.Text)}");
        async Task Both(string what,string capture)
        {
            at($"real server, {what}");
            other = second==null ? null : Saved(second);
            ShowTry();
            await RunSummary();
            if (second!=null && naming?.Id==other!.Id)
            {
                // The one offered name that the file name starts with.
                answers.Add($"{what}, other model: {Second.ResultNote.Text}");
                var close = ServerName.Items.OfType<string>().Where(n=>second!.StartsWith(n.Split('/')[^1],StringComparison.OrdinalIgnoreCase)).ToArray();
                Require(close.Length==1,$"{close.Length} names fit {second}");
                ServerName.SelectedItem = close[0];
                await RunSummary();
            }
            Keep(what,First);
            if (second!=null) Keep($"{what}, other model",Second);
            await Capture(capture);
            foreach (var card in second==null ? new[]{First} : [First,Second])
                Require(card.ResultDone.Visibility==Visibility.Visible || card.ResultNote.Text.Contains("Nothing was kept"),card.ResultNote.Text);
            Require(second==null || app==ModelScan.Ollama || First.ServerName!=Second.ServerName,"two different models");
        }
        await Both("summary","server-summary");
        Code("summary",new());
        await Press(EditPrompt);
        await Type(Prompt,"List only the tasks in this text, one per line.");
        await Both("own instruction","server-own");
        await Press(ResetPrompt);
        Go(TryItem,2);
        await Type(Fields,SampleFields);
        await Type(Input,SampleOrder);
        await Both("fields","server-fields");
        Code("fields",new(Fields: SampleFields));
        at("real server, long text");
        Go(TryItem);
        other = null;
        await Type(Input,string.Concat(Enumerable.Range(1,600).Select(i=>$"Gate {i} is open. "))[..7900]);
        await RunSummary();
        Keep("long text",First);
        Require(First.ResultDone.Visibility==Visibility.Visible || First.ResultNote.Text.Contains("longer than the model's limit of"),First.ResultNote.Text);
        at("real server, question");
        Go(TryItem,1);
        await Type(Question,"What is 2 + 2? Reply with the number only.");
        await SendQuestion();
        Require(runs[0].Outcome=="Completed",AskHint.Text);
        answers.Add($"question: {turns[0].Reply}");
        await Capture("server-ask");
        File.WriteAllText(Path.Combine(AppContext.BaseDirectory,"server-real.txt"),$"{app}\n\n{string.Join("\n\n",answers)}");
        ClearSession();

        // The code to copy, so it can be run outside Explorer.
        void Code(string what,Job job)
        {
            var (csharp,javascript) = TriedCode(chosen!,new(job),NameFor(chosen!,null),PortOf(app));
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,$"server-{what}.cs.txt"),csharp);
            File.WriteAllText(Path.Combine(AppContext.BaseDirectory,$"server-{what}.mjs.txt"),javascript);
        }
    }

    // Answers like Ollama and LM Studio, on a free port of this PC.
    sealed class FakeServer : IDisposable
    {
        readonly HttpListener listener = new();
        public int Port { get; }
        public string[] Names = [];
        public string Reply = "", Finish = "stop";
        public bool Hold;
        // Another model that answers.
        public string? Used;
        public int Status = 200;
        // A different reply for some models.
        public readonly Dictionary<string,string> Answers = [];
        // Replies to give one after the other, before the others.
        public readonly Dictionary<string,Queue<string>> Replies = [];
        public readonly List<string> Bodies = [];
        // Holds the reply once this many requests came in.
        public int HoldAfter = int.MaxValue;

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
                        while (Hold || Bodies.Count>=HoldAfter) await Task.Delay(50);
                        using var json = JsonDocument.Parse(body);
                        var model = json.RootElement.GetProperty("model").GetString()!;
                        var reply = Replies.TryGetValue(model,out var next) && next.TryDequeue(out var first) ? first : Answers.GetValueOrDefault(model,Reply);
                        answer = new { model = Used ?? model, choices = new[]{ new { finish_reason = Finish, message = new { content = reply } } } };
                    }
                    context.Response.StatusCode = Status;
                    context.Response.Close(JsonSerializer.SerializeToUtf8Bytes(answer),false);
                }
                catch (Exception ex) when (ex is HttpListenerException or ObjectDisposedException or InvalidOperationException or IOException) { }
            }
        }

        public void Dispose() => listener.Close();
    }
}
