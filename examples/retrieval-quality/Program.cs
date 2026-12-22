using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;

if (args.Length != 1 || args[0] is not ("evaluate" or "selftest")) return 2;
Quality.Test();
Console.WriteLine("PASS: synthetic splits, ranking, calibration, rejection and metrics");
if (args[0] == "selftest") return 0;

string root = AppContext.BaseDirectory;
var native = NativeLibrary.Load(Path.Combine(root, "onnxruntime.dll"));
NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
    name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
var env = OrtEnv.Instance();
env.DisableTelemetryEvents();
if (env.GetVersionString() != "1.28.3") { Console.WriteLine("BLOCKED: require ORT 1.28.3"); return 2; }
using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
options.AppendExecutionProvider_CPU();
var vocab = File.ReadAllLines(Path.Combine(root, "vocab.txt"));
foreach (var (name, file) in new[] { ("FP32", "minilm.onnx"), ("Compact", "minilm-avx2.onnx") })
{
    using var session = new InferenceSession(File.ReadAllBytes(Path.Combine(root, file)), options);
    Console.WriteLine($"{name} | ORT 1.28.3 CPU requested | documents=320 train=48 cal=48 eval=96");
    Quality.Run(Retrieval.Encoder(session, vocab));
}
return 0;
