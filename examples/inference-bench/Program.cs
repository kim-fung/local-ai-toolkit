using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.ML.OnnxRuntime;

CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
try
{
    if (args is ["compare"])
    {
        Console.WriteLine($"CPU requested | ORT 1.28.3 | intra/inter=1/1 | .NET {Environment.Version} | logical CPUs={Environment.ProcessorCount}");
        for (int pair = 1; pair <= 4; pair++)
        {
            string[] order = pair % 2 == 1 ? ["FP32", "Compact"] : ["Compact", "FP32"];
            foreach (string export in order)
            {
                var start = new ProcessStartInfo(Environment.ProcessPath) { UseShellExecute = false };
                start.ArgumentList.Add(typeof(Retrieval).Assembly.Location);
                start.ArgumentList.Add(export);
                start.ArgumentList.Add(pair.ToString());
                using var worker = Process.Start(start);
                worker.WaitForExit();
                if (worker.ExitCode != 0) return worker.ExitCode;
            }
        }
        Console.WriteLine("PASS: 8 fresh workers; descriptive samples only");
        return 0;
    }
    if (args is not ["FP32" or "Compact", "1" or "2" or "3" or "4"]) return 2;
    RunWorker(args[0], int.Parse(args[1]));
    return 0;
}
catch (Exception error)
{
    Console.Error.WriteLine($"Benchmark failed ({error.GetType().Name}); discard partial results.");
    return 1;
}

static void RunWorker(string export, int pair)
{
    var cold = Stopwatch.StartNew();
    string root = AppContext.BaseDirectory;
    string model = export == "FP32" ? "minilm.onnx" : "minilm-avx2.onnx";
    byte[] graph = File.ReadAllBytes(Path.Combine(root, model));
    string[] vocabulary = File.ReadAllLines(Path.Combine(root, "vocab.txt"));
    var native = NativeLibrary.Load(Path.Combine(root, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.28.3") throw new InvalidOperationException();
    using var options = new SessionOptions { IntraOpNumThreads = 1, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    var timer = Stopwatch.StartNew();
    using var session = new InferenceSession(graph, options);
    double setup = timer.Elapsed.TotalMilliseconds;
    var encode = Retrieval.Encoder(session, vocabulary);
    timer.Restart();
    encode(Retrieval.TimingText);
    double first = timer.Elapsed.TotalMilliseconds;
    cold.Stop();
    string id = $"pair={pair} export={export}";
    Console.WriteLine($"{id} coldMs={cold.Elapsed.TotalMilliseconds:F3} sessionMs={setup:F3} firstMs={first:F3}");

    // Cross length and load order independently over the four pairs.
    int[] lengths = pair <= 2 ? [1, 16] : [16, 1];
    int[] loads = pair is 1 or 4 ? [1, 2] : [2, 1];
    foreach (int repeats in lengths)
    {
        string text = string.Join(" ", Enumerable.Repeat(Retrieval.TimingText, repeats));
        foreach (int limit in loads) Measure(id, encode, text, repeats * 8 + 2, limit);
    }
    using var process = Process.GetCurrentProcess();
    Console.WriteLine($"{id} peakWorkingSetMiB={process.PeakWorkingSet64 / 1048576.0:F2}");
    GC.KeepAlive(graph);
}

static void Measure(string id, Func<string,float[]> encode, string text, int tokens, int limit)
{
    var options = new ParallelOptions { MaxDegreeOfParallelism = limit };
    void Dispatch(int count, Action<int> request)
    {
        if (limit == 1)
            for (int i = 0; i < count; i++) request(i);
        else Parallel.For(0, count, options, request);
    }
    Dispatch(4, _ => encode(text));
    double[] ms = new double[20];
    int active = 0, overlap = 0;
    var wall = Stopwatch.StartNew();
    Dispatch(ms.Length, i =>
    {
        if (Interlocked.Increment(ref active) == 2) Interlocked.Exchange(ref overlap, 1);
        long start = Stopwatch.GetTimestamp();
        encode(text);
        ms[i] = Stopwatch.GetElapsedTime(start).TotalMilliseconds;
        Interlocked.Decrement(ref active);
    });
    wall.Stop();
    Array.Sort(ms);
    double Percentile(int p) => ms[(int)Math.Ceiling(ms.Length * p / 100.0) - 1];
    string samples = string.Join(",", ms.Select(value => value.ToString("F3")));
    Console.WriteLine($"{id} tokens={tokens} limit={limit} observed={1+overlap} n={ms.Length} p50Ms={Percentile(50):F3} p95Ms={Percentile(95):F3} requestsPerSec={ms.Length / wall.Elapsed.TotalSeconds:F2} sortedMs={samples}");
}
