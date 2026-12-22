using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

if (args.Length != 1 || args[0] != "quality") return 2;
var root = AppContext.BaseDirectory;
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
    var tokenizer = new Tokenizer(Path.Combine(root,"tokenizer.json"), model.GetProperty("type").GetString());
    int width = model.GetProperty("vocab_size").GetInt32();
    using var options = new SessionOptions { IntraOpNumThreads = 4, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    using var session = new InferenceSession(Path.Combine(root,"model.onnx"), options);
    foreach (var item in Corpus.Cases)
    {
        string grade;
        try
        {
            var answer = Generate.Complete(session, tokenizer, width, item.Request);
            grade = item.Grade(answer.Text);
        }
        catch (InvalidDataException ex) when (ex.Message is "Incomplete generation" or "Output rejected")
        {
            grade = "incomplete";
        }
        catch (DecoderFallbackException) { grade = "incomplete"; }
        Console.WriteLine($"{item.Id}:{grade}");
    }
    return 0;
}
catch (TimeoutException) { return 3; }
catch (Exception) { return 2; }
