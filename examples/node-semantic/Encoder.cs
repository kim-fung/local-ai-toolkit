using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

if (args is ["compiled"]) return 0;
if (args is not ["batch"]) return 2;
try
{
    // One bounded JSON message, EOF, then one response. No path or model fields.
    var buffer = new char[1024];
    int size = Console.In.ReadBlock(buffer, 0, buffer.Length);
    if (size == buffer.Length) return 2;
    var texts = JsonSerializer.Deserialize<string[]>(buffer.AsSpan(0, size));
    if (texts is not { Length: 3 } || texts.Any(t => t is not { Length: > 0 and <= 120 })) return 2;

    string dir = AppContext.BaseDirectory;
    var native = NativeLibrary.Load(Path.Combine(dir, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.28.3") return 2;
    using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    using var session = new InferenceSession(File.ReadAllBytes(Path.Combine(dir, "minilm.onnx")), options);
    var encode = Retrieval.Encoder(session, File.ReadAllLines(Path.Combine(dir, "vocab.txt")));
    Console.WriteLine(JsonSerializer.Serialize(texts.Select(encode)));
    return 0;
}
catch { return 2; }
