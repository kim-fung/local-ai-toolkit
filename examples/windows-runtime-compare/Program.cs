using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;

if (args is not ["--run-local", "1.28.3" or "1.32.0"]) return 2;
CultureInfo.CurrentCulture = CultureInfo.InvariantCulture;
string stage = "runtime";
try
{
    var cold = Stopwatch.StartNew();
    var native = NativeLibrary.Load(Path.Combine(AppContext.BaseDirectory, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != args[1]) throw new InvalidOperationException();
    using var options = new SessionOptions { IntraOpNumThreads = 1, InterOpNumThreads = 1 };
    options.AppendExecutionProvider_CPU();
    stage = "MobileNet load";
    var bytes = File.ReadAllBytes("mobilenetv2-12.onnx");
    var timer = Stopwatch.StartNew();
    using var session = new InferenceSession(bytes, options);
    double setup = timer.Elapsed.TotalMilliseconds;
    stage = "inference";
    string[] names = ["clock", "ball", "stripes"];
    var images = names.Select(Vision.Fixture).ToArray();
    timer.Restart();
    var first = Vision.Scores(session, images[0]);
    double firstMs = timer.Elapsed.TotalMilliseconds;
    cold.Stop();
    var devices = env.GetEpDevices().Select(d => d.EpName).Distinct().ToArray();
    Console.WriteLine($"ORT {env.GetVersionString()} | registered EP devices: {string.Join(',', devices)} | CPU requested 1/1");
    Console.WriteLine($"MobileNet float32 [1,3,224,224] -> [1,1000] | session={setup:F3} first={firstMs:F3} cold={cold.Elapsed.TotalMilliseconds:F3} ms");
    var scores = new List<float[]> { first, Vision.Scores(session, images[1]), Vision.Scores(session, images[2]) };
    static int Winner(float[] row) => Array.IndexOf(row, row.Max());
    var warm = new List<double>();
    double drift = 0;
    for (int repeat = 0; repeat < 5; repeat++)
    for (int i = 0; i < images.Length; i++)
    {
        timer.Restart();
        var row = Vision.Scores(session, images[i]);
        warm.Add(timer.Elapsed.TotalMilliseconds);
        drift = Math.Max(drift, row.Zip(scores[i], (x,y) => Math.Abs(x-y)).Max());
        if (Winner(row) != Winner(scores[i]) || drift > 1e-4) throw new InvalidDataException();
    }
    warm.Sort();
    Console.WriteLine($"warm n={warm.Count} median={warm[warm.Count/2]:F3} range={warm.First():F3}..{warm.Last():F3} ms | max repeat delta={drift:G5}");
    for (int i = 0; i < names.Length; i++)
    {
        var top = scores[i].Index().OrderByDescending(p => p.Item).Take(5).Select(p => p.Index).ToArray();
        Console.WriteLine($"{names[i]} top5={string.Join(',', top)} peak={scores[i].Max():F6}");
        if ((i == 0 && !top.Any(id => id is 409 or 892)) || (i == 1 && !top.Contains(852)))
            throw new InvalidDataException();
    }

    stage = "negative controls";
    void ExpectFailure(string test, string expected, Action action)
    {
        try { action(); }
        catch (OnnxRuntimeException e) when (e.Message.Contains(expected, StringComparison.OrdinalIgnoreCase))
        {
            Console.WriteLine($"rejected {test}: {expected}");
            return;
        }
        throw new InvalidDataException();
    }
    ExpectFailure("invalid graph", "protobuf", () => { using var bad = new InferenceSession(new byte[] { 0xff }, options); });
    // This pinned ModelProto starts with field 1, IR version 7. Change only the in-memory copy.
    if (bytes[0] != 8 || bytes[1] != 7) throw new InvalidDataException();
    var future = (byte[])bytes.Clone();
    future[1] = 99;
    ExpectFailure("future IR", "Unsupported model IR version: 99", () => { using var bad = new InferenceSession(future, options); });
    ExpectFailure("wrong channels", "Got invalid dimensions for input", () =>
    {
        using var input = OrtValue.CreateTensorValueFromMemory(new float[224*224], [1,1,224,224]);
        using var run = new RunOptions();
        using var result = session.Run(run, new Dictionary<string, OrtValue> { [session.InputMetadata.Single().Key] = input }, session.OutputMetadata.Keys.ToArray());
    });
    if (!Vision.Scores(session, images[0]).SequenceEqual(first)) throw new InvalidDataException();
    Console.WriteLine("recovery: valid clock repeated after errors");
    using var writer = new BinaryWriter(File.Create("scores.bin"));
    foreach (float score in scores.SelectMany(row => row)) writer.Write(score);
    return 0;
}
catch (Exception e)
{
    Console.Error.WriteLine($"FAIL: {stage} ({e.GetType().Name}, {e.HResult:X8}); discard partial results");
    return 1;
}
