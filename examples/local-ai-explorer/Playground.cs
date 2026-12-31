using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace Desk;

public sealed partial class Shell
{
    const string Small = "Qwen2.5";
    const string CaptionModel = "ViT-GPT-2";
    const string CopyPrompt = "Write only the word MAPLE. No punctuation.";
    const string InvalidPrompt = "Enter a short prompt with printable ASCII or line breaks.";
    static readonly (string Key,int Page,int Category,string Description,string Pins)[] Catalog = [
        ("Qwen",1,1,"Qwen3 1.7B · Chat · Foundry cache","cached-qwen/pins.psd1 (Medium)"),
        (Small,8,1,"Qwen2.5 0.5B · Playground · Foundry cache","cached-qwen/pins.psd1 (Small)"),
        ("MiniLM",2,2,"Sentence embeddings · Evaluation folder","pretrained/assets.ps1 (Retrieval)"),
        ("MobileNet",3,3,"MobileNetV2 · ImageNet labels · Evaluation folder","pretrained/assets.ps1 (Vision)"),
        (CaptionModel,3,3,"Image captions · Caption assets","local-caption/assets.ps1")
    ];
    Dictionary<string,long> sizes = new();
    string SizeOf(string key) => sizes.TryGetValue(key,out var size) ? $"{size/1048576d:N1} MiB" : "Size unknown";

    void SelectModel(string key)
    {
        selectedModel=key;
        StorageModel.SelectedIndex=Array.FindIndex(Catalog,x=>x.Key==key);
    }

    void ReviewModel()
    {
        if (StorageModel.SelectedIndex<0) return;
        var entry=Catalog[StorageModel.SelectedIndex];
        var files=readiness.GetValueOrDefault(entry.Key,"Unchecked");
        var result=outcomes.GetValueOrDefault(entry.Key,"Not run");
        ReadinessSummary.Text=$"{files}   /   {SizeOf(entry.Key)}   /   Last run: {result}";
        Recovery.FontWeight=files=="Hash mismatch" ? ReadinessSummary.FontWeight : CheckedAt.FontWeight;
        Recovery.Text=Layout.Packaged ? "This copy has no scripts for these models. Build Explorer from the source to check or run them." : Manual.IsOn ? "Manual tools only. File checks and model runs are off in Privacy & settings." : files switch {
            "Missing files" => "Preview acquisition to find the required files. Check again after restoring approved copies.",
            "Hash mismatch" => "Do not use these files. Compare them with the pinned revision, then check again.",
            "Not local" or "Cannot verify" => "Check access to local, unlinked copies of the pinned files, then retry the file check.",
            _ when result=="Cleanup incomplete" => "Close Explorer before inspecting temporary worker files. Resolve cleanup before retrying.",
            _ when result=="Token cap reached" => "The reply was discarded. Ask for a shorter answer or choose a higher cap in Playground if available.",
            _ when result is "Failed" or "Timed out" => "Check PowerShell 7, the cached runtime and free space. Recheck files before retrying.",
            "Files verified" => "The files matched at the last check. Only a task run tests the CPU runtime.",
            _ => "Check local files before trying the model, or continue without it."
        };
        Fallback.Content=entry.Category switch { 1=>"Open sentence extraction", 2=>"Open keyword search", _=>"Open pixel check" };
        RulesGuide.Content=entry.Category switch { 1=>"Preview chat guide", 2=>"Preview search guide", _=>"Preview vision guide" };
    }

    void FocusFallback() => FocusFallback(Catalog[StorageModel.SelectedIndex].Category);

    void FocusFallback(int page)
    {
        Control target=page switch {
            1 => Prompt.Text.Trim().Length==0 ? Prompt : Extract,
            2 when sources.Count==0 => Draft.Text.Length>0 ? Draft : SourcePath.Text.Length>0 ? SourcePath : Sample,
            2 => Query.Text.Trim().Length==0 ? Query : Find,
            _ => Choice
        };
        target.Focus(FocusState.Programmatic);
    }

    void OpenFallback()
    {
        if (active!=null) return;
        var page=Catalog[StorageModel.SelectedIndex].Category;
        Go(page);
        Status.Text=page switch {
            1 => "Use the Chat message and choose First sentence only. Playground text stays in Playground.",
            2 when sources.Count==0 => "Add a source or load the sample, then choose Find keywords.",
            2 => "Enter a term and choose Find keywords. Your collection is unchanged.",
            _ => "Choose a drawing to inspect its red pixels. This is not a prediction."
        };
        FocusFallback();
    }

    void OpenRulesGuide()
    {
        if (active!=null) return;
        Framework.SelectedIndex=0;
        RuntimeChoice.SelectedIndex=0;
        Capability.SelectedIndex=Catalog[StorageModel.SelectedIndex].Category;
        Go(7);
        Status.Text=SaveGuide.IsEnabled
            ? $"WinUI {Selected(Capability)} preview with built-in rules. Nothing saved. Return to Explorer tools in My models (Alt+M)."
            : "Preview unavailable. Nothing saved. Return to Explorer tools in My models (Alt+M).";
        Guide.Focus(FocusState.Programmatic);
    }

    void PreviewStorage(bool cleanup)
    {
        var entry=Catalog[StorageModel.SelectedIndex];
        var plan=cleanup ? "Cleanup preview only. Close active workers and review shared cache users before removing any files outside Explorer. Actual space reclaimed is unknown."
            : "Acquisition preview only. Confirm source, license, disk space and approval before obtaining missing files separately. Recheck hashes before use.";
        PlanText.Text=$"{plan}\n{entry.Description} · {readiness.GetValueOrDefault(entry.Key,"Unchecked")} · {SizeOf(entry.Key)}\nReview examples/{entry.Pins}. No files changed.";
    }

    string Explain(string name) => readiness.GetValueOrDefault(name) switch {
        "Missing files" => $"{name}: last check found missing assets. Review the acquisition preview in Models or use manual tools.",
        "Hash mismatch" => $"{name}: last check found different file contents. Review the pins or choose a manual tool under Explorer tools in My models (Alt+M).",
        "Not local" or "Cannot verify" => $"{name}: check local access and use unlinked files. Retry Check local files in Models.",
        _ => $"{name} failed. Check local files in Models, free space, PowerShell 7 and cached ONNX Runtime 1.28.3. " +
            (name is "Qwen" or Small ? "Try a shorter prompt and request one ASCII line." : "Try manual tools.")
    };

    void InitLab()
    {
        Filter.SelectionChanged += (_,_)=>Refresh();
        StorageModel.SelectionChanged += (_,_)=>{ PlanText.Text=""; ReviewModel(); };
        Fallback.Click += (_,_)=>OpenFallback();
        RulesGuide.Click += (_,_)=>OpenRulesGuide();
        Acquire.Click += (_,_)=>PreviewStorage(false);
        Cleanup.Click += (_,_)=>PreviewStorage(true);
        InsertExample.Click += (_,_)=>LoadExample();
        LabPrompt.TextChanged += (_,_)=>{
            ResetLab();
            if (Status.Text==InvalidPrompt) Status.Text=Manual.IsOn ? "Manual tools only." : Ready;
        };
        foreach (var box in new[]{TargetModel,TokenLimit,Threads}) box.SelectionChanged += (_,_)=>ResetLab();
        Compare.Click += async (_,_)=>await RunLab();
        LoadExample();
        ResetLab();
    }

    void LoadExample() => LabPrompt.Text=Example.SelectedIndex switch {
        1=>"Summarize in one short sentence: Mira chose tulips for April. Delivery date is open.",
        2=>"Return the departure time only: The ferry leaves the east dock at 08:30.",
        _=>CopyPrompt
    };

    void ResetLab()
    {
        Compare.Content=TargetModel.SelectedIndex==0 ? "Run comparison" : "Run model";
        MediumReply.Text=SmallReply.Text="Not run";
        MediumStats.Text=SmallStats.Text="";
    }

    sealed class OutputLimit : Exception { }
    static Reply ParseReply(string raw,int limit)
    {
        using var json=JsonDocument.Parse(raw);
        if (json.RootElement.TryGetProperty("LimitReached",out var cap) && cap.GetBoolean()) throw new OutputLimit();
        var reply=json.RootElement.Deserialize<Reply>() ?? throw new InvalidDataException();
        if (string.IsNullOrWhiteSpace(reply.Text) || reply.Text.Any(c=>c<' ' || c>'~') || reply.Count<1 || reply.Count>=limit ||
            !double.IsFinite(reply.TotalMs) || !double.IsFinite(reply.FirstMs) || reply.FirstMs<=0 || reply.TotalMs<reply.FirstMs)
            throw new InvalidDataException();
        return reply;
    }

    async Task RunLab()
    {
        if (active!=null || Manual.IsOn || Layout.Packaged) return;
        var input=LabPrompt.Text.ReplaceLineEndings("\n").Trim();
        if (input.Length is 0 or >360 || input.Any(c=>c!='\n' && (c<' ' || c>'~')))
        {
            Status.Text=InvalidPrompt;
            return;
        }
        ResetLab();
        int limit=int.Parse(Selected(TokenLimit)), threads=int.Parse(Selected(Threads));
        var payload=JsonSerializer.Serialize(new {input,limit,threads});
        int target=TargetModel.SelectedIndex;
        foreach (var small in new[]{false,true})
        {
            if (target!=0 && (target==2)!=small) continue;
            var name=small ? Small : "Qwen";
            var output=small ? SmallReply : MediumReply;
            var stats=small ? SmallStats : MediumStats;
            output.Text="Checking files and generating…";
            await Run(name,true,async token=>{
                var clock=Stopwatch.StartNew();
                var raw=await Semantic.Run(small ? "small.ps1" : "answer.ps1",payload,TimeSpan.FromSeconds(120),token,_=>{});
                var wall=clock.Elapsed.TotalMilliseconds;
                var reply=ParseReply(raw,limit);
                var details=$"{reply.Count} tokens · {reply.Text.Length} characters\n{reply.FirstMs:N0} ms to first token · {reply.TotalMs:N0} ms generation\n{wall:N0} ms including worker setup and cleanup";
                var check=input!=CopyPrompt ? "" : reply.Text=="MAPLE" ? "Exact match\n" : "Not an exact match\n";
                return ()=>{ output.Text=reply.Text; stats.Text=check+details; timing+="\n"+details; };
            }, $"Playground · {(small ? "Qwen2.5 0.5B" : "Qwen3 1.7B")} · cap {limit} · {threads} CPU threads");
            if (closing || discardActivity) return;
            if (!outcomes.TryGetValue(name,out var result)) return;
            if (result!="Completed") output.Text=Status.Text;
            if (result is "Cancelled" or "Cleanup incomplete") return;
        }
    }
}
