using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.ML.OnnxRuntime;

if (args.Length != 1 || args[0] is not ("Small" or "Medium" or "Return")) return 2;
using var deadline = new Timer(_ => Environment.Exit(3), null, 60000, Timeout.Infinite);
using var process = Process.GetCurrentProcess();
const string request = "Summarize all decisions and open questions in one sentence. Note: Mira chose tulips for April. The team rejected roses. Delivery date is open.";
string stage = "runtime";
try
{
    var root = AppContext.BaseDirectory;
    var native = NativeLibrary.Load(Path.Combine(root,"onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name,_,_) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.28.3") return 2;
    using var config = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(root,"genai_config.json")));
    var model = config.RootElement.GetProperty("model");
    var width = model.GetProperty("vocab_size").GetInt32();
    var tokenizer = new Tokenizer(Path.Combine(root,"tokenizer.json"),model.GetProperty("type").GetString());
    using var options = new SessionOptions { IntraOpNumThreads = 4, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    stage = "load";
    var before = process.WorkingSet64;
    var start = Cpu();
    var load = Stopwatch.StartNew();
    using var session = new InferenceSession(Path.Combine(root,"model.onnx"), options);
    load.Stop();
    process.Refresh();
    var loaded = process.WorkingSet64;
    string reference = null;
    (long Begin,long End) Run(string label)
    {
        long begin = Stopwatch.GetTimestamp();
        var r = Generate.Complete(session,tokenizer,width,request);
        long end = Stopwatch.GetTimestamp();
        reference ??= r.Text;
        double rate = 1000*(r.Count-1)/(r.TotalMs-r.FirstMs);
        Console.WriteLine(FormattableString.Invariant($"{label} {r.Count} {r.FirstMs:F2} {r.TotalMs:F2} {rate:F2}"));
        if (r.Count < 2 || r.Text != reference || !double.IsFinite(rate) || rate <= 0) throw new InvalidDataException();
        return (begin,end);
    }
    stage = "first";
    Run(stage);
    if (args[0] != "Return")
    {
        stage = "warm";
        for (int i=1;i<=3;i++) Run($"warm{i}");
        stage = "pair";
        using var gate = new Barrier(2);
        Task<(long Begin,long End)> Start(string label) => Task.Run(() => {
            if (!gate.SignalAndWait(5000)) throw new TimeoutException();
            return Run(label);
        });
        var a = Start("pair1");
        var b = Start("pair2");
        Task.WaitAll(a,b);
        var left = a.Result;
        var right = b.Result;
        if (Math.Max(left.Begin,right.Begin) >= Math.Min(left.End,right.End)) throw new InvalidOperationException();
        var wall = Stopwatch.GetElapsedTime(Math.Min(left.Begin,right.Begin),Math.Max(left.End,right.End));
        Console.WriteLine(FormattableString.Invariant($"wall {wall.TotalMilliseconds:F2}"));
        stage = "cancel";
        long signal = 0;
        try
        {
            Generate.Complete(session,tokenizer,width,request,_ => {
                signal = Stopwatch.GetTimestamp();
                throw new OperationCanceledException();
            });
            throw new InvalidOperationException();
        }
        catch (OperationCanceledException) when (signal != 0)
        {
            Console.WriteLine(FormattableString.Invariant($"cancel {Stopwatch.GetElapsedTime(signal).TotalMilliseconds:F3}"));
        }
        stage = "recovery";
        Run(stage);
    }
    stage = "metrics";
    var finish = Cpu();
    var capacity = finish.Total-start.Total;
    if (capacity <= 0) throw new InvalidDataException();
    double external = 100.0*(capacity-(finish.Idle-start.Idle)-(finish.Own-start.Own))/capacity;
    process.Refresh();
    const double mib = 1048576;
    Console.WriteLine(FormattableString.Invariant($"metrics {load.Elapsed.TotalMilliseconds:F2} {before/mib:F1} {loaded/mib:F1} {process.PeakWorkingSet64/mib:F1} {external:F2}"));
    return 0;
}
catch { Console.WriteLine($"failed {stage}"); return 1; }

(long Idle,long Total,long Own) Cpu()
{
    if (!GetSystemTimes(out long idle,out long kernel,out long user)) throw new InvalidOperationException();
    return (idle,kernel+user,process.TotalProcessorTime.Ticks);
}
[DllImport("kernel32.dll")]
static extern bool GetSystemTimes(out long idle,out long kernel,out long user);
