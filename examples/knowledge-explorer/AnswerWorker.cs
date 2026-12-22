using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

try
{
    var root = AppContext.BaseDirectory;
    var native = NativeLibrary.Load(Path.Combine(root, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.28.3") return 2;
    var input = JsonSerializer.Deserialize<string[]>(Console.ReadLine());
    if (input is not [string question, string passage]) return 2;
    using var config = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(root, "genai_config.json")));
    var model = config.RootElement.GetProperty("model");
    var tokenizer = new Tokenizer(Path.Combine(root, "tokenizer.json"), model.GetProperty("type").GetString());
    using var options = new SessionOptions { IntraOpNumThreads = 4, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    using var session = new InferenceSession(Path.Combine(root, "model.onnx"), options);
    string prompt = $"Question: {question}\nSource: {passage}\nAnswer by copying the entire source sentence exactly, including punctuation. Output only that sentence.";
    var result = Generate.Complete(session, tokenizer, model.GetProperty("vocab_size").GetInt32(), prompt);
    Console.WriteLine(JsonSerializer.Serialize(result.Text));
    return 0;
}
catch { return 2; }
