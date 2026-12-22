using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

try
{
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
    var texts = JsonSerializer.Deserialize<string[]>(Console.ReadLine());
    // At most 28 normalized vectors per bounded pipe response.
    byte[] Vector(string text)
    {
        try { return encode(text).Select(x => (byte)(128 + Math.Round(127 * x))).ToArray(); }
        catch (InvalidOperationException) { return Array.Empty<byte>(); }
    }
    Console.WriteLine(JsonSerializer.Serialize(texts.Select(Vector)));
    return 0;
}
catch { return 2; }
