using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;

if (args.Length != 2 || args[0] is not ("selftest" or "infer" or "ask" or "image") || args[1] is not ("Vision" or "Retrieval" or "Compact" or "Compare")) return 2;
string stage = "preprocessing controls";
try
{
    if (args[0] == "selftest" || args[1] == "Vision") Vision.SelfTest();
    if (args[0] == "selftest" || args[1] != "Vision") Retrieval.SelfTest();
    Console.WriteLine("PASS: local preprocessing and output controls");
    if (args[0] == "selftest") return 0;
    bool vision = args[1] == "Vision";
    string root = AppContext.BaseDirectory;
    stage = "validate fixture";
    byte[] rgb = args[0] == "image" ? Vision.DecodePpm(File.ReadAllBytes(Path.Combine(root,"input.ppm"))) : null;
    stage = "read verified private copies";
    string[] terms = File.ReadAllLines(Path.Combine(root, vision ? "synset.txt" : "vocab.txt"));
    string model = vision ? "mobilenetv2-12.onnx" : args[1] == "Compact" ? "minilm-avx2.onnx" : "minilm.onnx";
    byte[] graph = File.ReadAllBytes(Path.Combine(root, model));
    stage = "runtime initialization";
    var native = NativeLibrary.Load(Path.Combine(root, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.28.3") { Console.WriteLine("BLOCKED: require ORT 1.28.3"); return 2; }
    using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    stage = "session construction";
    var timer = Stopwatch.StartNew();
    using var session = new InferenceSession(graph, options);
    double startup = timer.Elapsed.TotalMilliseconds;
    Console.WriteLine($"{args[1]} | ORT 1.28.3 | CPU EP requested; no placement trace");
    foreach (var pair in session.InputMetadata.Concat(session.OutputMetadata))
        Console.WriteLine($"  {pair.Key} {pair.Value.ElementType.Name}[{string.Join(',', pair.Value.Dimensions)}]");

    if (args[0] == "image")
    {
        stage = "classify P6 image";
        Vision.Classify(session, terms, rgb);
        return 0;
    }
    if (args[0] == "ask")
    {
        stage = "search notices";
        Console.WriteLine("One synthetic English query (no private data):");
        var input = new char[4097];
        int used = 0;
        while (used < input.Length && Console.Read() is int c && c >= 0 && c != '\n' && c != '\r') input[used++] = (char)c;
        if (used == input.Length) throw new InvalidDataException();
        Retrieval.Search(session, terms, new string(input,0,used));
        return 0;
    }

    if (args[1] == "Compare")
    {
        stage = "compare pinned exports";
        using var compact = new InferenceSession(File.ReadAllBytes(Path.Combine(root, "minilm-avx2.onnx")), options);
        Retrieval.Compare(session, compact, terms);
        return 0;
    }
    stage = "repeatability";
    var pixels = new byte[3*224*224];
    for (int i = 0; i < pixels.Length; i++) pixels[i] = (byte)(i % 251);
    Func<float[]> Predict = vision ? () => Vision.Scores(session, pixels) : Retrieval.TimingProbe(session, terms);
    timer.Restart();
    var baseline = Predict();
    double first = timer.Elapsed.TotalMilliseconds;
    if (baseline.Length != (vision ? 1000 : 384) || baseline.Any(v => !float.IsFinite(v)))
        throw new InvalidDataException();
    var elapsed = new double[20];
    for (int i = 0; i < elapsed.Length; ++i)
    {
        timer.Restart();
        var sample = Predict();
        elapsed[i] = timer.Elapsed.TotalMilliseconds;
        if (sample.Length != baseline.Length || sample.Where((v, j) => !float.IsFinite(v) || Math.Abs(v - baseline[j]) > 1e-4f).Any())
            throw new InvalidDataException();
    }
    Array.Sort(elapsed);
    stage = "task evaluation";
    if (vision) Vision.Run(session, terms); else Retrieval.Run(session, terms);
    using var process = Process.GetCurrentProcess();
    process.Refresh();
    long peak = process.PeakWorkingSet64;
    Console.WriteLine(FormattableString.Invariant($"ms session={startup:F3} first={first:F3} warmN=20 median={(elapsed[9]+elapsed[10])/2:F3} p95={elapsed[18]:F3} processPeakMiB={peak/1048576.0:F1}"));
    Console.WriteLine("PASS: inference and repeatability; installed application and hardware placement unverified");
    return 0;
}
catch (Exception e)
{
    Console.Error.WriteLine($"FAIL: {stage} ({e.GetBaseException().GetType().Name})");
    return 1;
}
