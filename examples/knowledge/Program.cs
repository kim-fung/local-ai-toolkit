using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;
using static Knowledge;

if (args.Length!=1 || args[0] is not ("knowledge" or "conversation")) return 2;
var root=AppContext.BaseDirectory;
var stage="runtime";
try
{
    var native=NativeLibrary.Load(Path.Combine(root,"onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly,(name,_,_) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env=OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString()!="1.28.3") return 2;
    using var options=new SessionOptions { IntraOpNumThreads=4, InterOpNumThreads=1 };
    options.AppendExecutionProvider_CPU();
    stage="MiniLM";
    using var encoder=new InferenceSession(Path.Combine(root,"minilm.onnx"),options);
    var encode=Retrieval.Encoder(encoder,File.ReadAllLines(Path.Combine(root,"vocab.txt")));
    stage="Qwen";
    using var config=JsonDocument.Parse(File.ReadAllBytes(Path.Combine(root,"genai_config.json")));
    var model=config.RootElement.GetProperty("model");
    var tokenizer=new Tokenizer(Path.Combine(root,"tokenizer.json"),model.GetProperty("type").GetString());
    int width=model.GetProperty("vocab_size").GetInt32();
    using var decoder=new InferenceSession(Path.Combine(root,"model.onnx"),options);
    stage="knowledge";
    var app=new Knowledge(encode,(request,progress)=>Generate.Complete(decoder,tokenizer,width,request,progress).Text);
    var garden=new Question("garden","location");
    var music=new Question("music","location");
    const string Garden="The garden workshop is in Maple Hall. [garden@1:0-37]";
    const string Music="The music workshop is in Cedar Hall. [music@1:0-36]";
    bool passed=true;
    void Check(string name, Question question, string expected, int calls, bool stream=false,
               bool cancel=false, Action beforePublish=null)
    {
        int start=app.Calls;
        bool completed=false;
        var result=app.Ask(question,stream,cancel,beforePublish==null ? null : () => {
            completed=true;
            beforePublish();
        });
        bool ok=result==expected && app.Calls-start==calls && (beforePublish==null || completed) &&
            (!stream || calls==0 || (cancel ? app.Tokens==1 : app.Tokens>1));
        Console.WriteLine($"{name}: {result} | {(ok ? "PASS" : "FAIL")}");
        passed &= ok;
    }
    if (args[0]=="conversation")
    {
        Check("orphan",null,"ABSTAIN",0);
        Check("opening",garden,Garden,1,true);
        Check("follow-up",null,"The garden workshop starts at noon. [garden@1:38-73]",1,true);
        Check("cancel",garden,"CANCELLED",1,true,true);
        Check("discarded history",null,"ABSTAIN",0);
        Check("recovery",music,Music,1,true);
        app.Revoke("music");
        Check("revoked history",null,"ABSTAIN",0);
    }
    else
    {
        // Inject invalid candidate responses separately from the live generator checks.
        string[] invalid=["The garden workshop is in Oak Hall.","The garden workshop is in Maple Hall. Free entry.",
            "The garden workshop is in Maple Hall. [garden@1:0-37]", "The garden workshop is in Maple"];
        int next=0;
        var faults=new Knowledge(encode,(_,_)=>invalid[next++]);
        foreach (var _ in invalid)
            if (faults.Ask(garden,trace:false)!="ABSTAIN" || faults.Ask(null,trace:false)!="ABSTAIN") return 1;
        if (next!=invalid.Length) return 1;
        Console.WriteLine("Injected invalid candidates rejected=4");
        Check("garden",garden,Garden,1);
        Check("music",music,Music,1);
        Check("unsupported",new("garden","price"),"ABSTAIN",0);
        Check("denied",new("archive","location"),"ABSTAIN",0);
        Check("stale revision",garden,"ABSTAIN",1,beforePublish:app.ReviseGarden);
        Check("stale index",garden,"ABSTAIN",0);
        Check("recovery",music,Music,1);
        Check("late revocation",music,"ABSTAIN",1,beforePublish:()=>app.Revoke("music"));
        Check("revoked",music,"ABSTAIN",0);
    }
    Console.WriteLine($"{args[0]}: {(passed ? "PASS" : "FAIL")} generations={app.Calls}");
    return passed ? 0 : 1;
}
catch (Exception error)
{
    Console.Error.WriteLine($"Incomplete: {stage} ({error.GetBaseException().GetType().Name})");
    return stage=="knowledge" ? 1 : 2;
}
