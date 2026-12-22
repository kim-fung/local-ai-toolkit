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
    using var request = JsonDocument.Parse(Console.ReadLine());
    var prompt = request.RootElement.GetProperty("input").GetString();
    var limit = request.RootElement.GetProperty("limit").GetInt32();
    var threads = request.RootElement.GetProperty("threads").GetInt32();
    if (limit is not (16 or 32 or 64) || threads is not (1 or 2 or 4)) return 2;
    if (string.IsNullOrWhiteSpace(prompt) || prompt.Length > 360) return 2;
    using var config = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(root, "genai_config.json")));
    var model = config.RootElement.GetProperty("model");
    var tokenizer = new Tokenizer(Path.Combine(root, "tokenizer.json"), model.GetProperty("type").GetString());
    using var options = new SessionOptions { IntraOpNumThreads = threads, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    using var session = new InferenceSession(Path.Combine(root, "model.onnx"), options);
    int count = 0;
    var result = Generate.Complete(session, tokenizer, model.GetProperty("vocab_size").GetInt32(), prompt,
        partialText => {
            if (++count >= limit) throw new LimitReached();
            Console.WriteLine(JsonSerializer.Serialize(partialText));
        });
    Console.WriteLine(JsonSerializer.Serialize(new { result.Text, result.Count, result.FirstMs, result.TotalMs }));
    return 0;
}
catch (LimitReached) { Console.WriteLine("{\"LimitReached\":true}"); return 0; }
catch { return 2; }

sealed class LimitReached : Exception { }
