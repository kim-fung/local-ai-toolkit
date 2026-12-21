using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

if (args.Length != 1 || args[0] is not ("inspect" or "generate")) return 2;
var root = AppContext.BaseDirectory;
var stage = "runtime";
try
{
    var native = NativeLibrary.Load(Path.Combine(root,"onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name,_,_) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.28.3") return 2;
    using var config = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(root,"genai_config.json")));
    var model = config.RootElement.GetProperty("model");
    using var options = new SessionOptions { IntraOpNumThreads = 4, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    stage = "session";
    using var session = new InferenceSession(Path.Combine(root,"model.onnx"), options);
    Console.WriteLine($"{model.GetProperty("type").GetString()} inputs={session.InputMetadata.Count} outputs={session.OutputMetadata.Count}");
    foreach(var pair in session.InputMetadata.Concat(session.OutputMetadata))
        if (!pair.Key.Contains('.') || pair.Key.Contains(".0."))
            Console.WriteLine($"{pair.Key} {pair.Value.ElementType.Name}[{string.Join(',',pair.Value.Dimensions)}]");
    if(args[0]=="inspect") return 0;
    stage="tokenizer";
    var tokenizer = new Tokenizer(Path.Combine(root,"tokenizer.json"),model.GetProperty("type").GetString());
    stage="generation";
    return Generate.Run(session,tokenizer,model.GetProperty("vocab_size").GetInt32());
}
catch(Exception error)
{
    Console.Error.WriteLine($"Incomplete: {stage} ({error.GetBaseException().GetType().Name})");
    return stage=="generation"?1:2;
}
