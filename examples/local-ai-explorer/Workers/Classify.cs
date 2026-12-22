using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

var root = AppContext.BaseDirectory;
var native = NativeLibrary.Load(Path.Combine(root,"onnxruntime.dll"));
NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly,(name,_,_)=>name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
var env = OrtEnv.Instance();
env.DisableTelemetryEvents();
if (env.GetVersionString()!="1.28.3") return 2;
using var options = new SessionOptions { IntraOpNumThreads=2, InterOpNumThreads=1 };
options.AppendExecutionProvider_CPU();
using var session = new InferenceSession(Path.Combine(root,"mobilenetv2-12.onnx"),options);
Vision.Classify(session,File.ReadAllLines(Path.Combine(root,"synset.txt")),Drawing.Pixels(JsonSerializer.Deserialize<bool>(Console.ReadLine())));
return 0;
