using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using Microsoft.ML.OnnxRuntime;

if (args.Length is not (7 or 8)) return 2;
string action = args[0], model = args[1], root = args[2], id = args[3], method = args[4];
double? threshold = null;
if (args.Length == 8)
{
    if (action != "search" || !double.TryParse(args[7], NumberStyles.AllowDecimalPoint,
        CultureInfo.InvariantCulture, out double value) || !(value >= 0 && value <= 1)) return 2;
    threshold = value;
}
string lexical = "v1/site-sentence/word-set/lexical";
string stage = "open exclusive store";
try
{
    string working = action == "init" ? Path.Combine(AppContext.BaseDirectory, "state") : root;
    using var store = new Store(working);
    if (action is "init" or "selftest" or "evaluate") store.Initialize();
    if (action is "update" or "delete" or "revoke")
    {
        stage = "change current catalog entry";
        store.Change(action, id);
        Console.WriteLine($"{action} {id}: catalog committed; old index blocked until Build or Rollback");
        return 0;
    }
    if (action == "selftest")
    {
        stage = "fixture controls";
        Retrieval.SelfTest();
        Tests.Run(store, root, lexical);
        return 0;
    }

    void Run(string contract, Func<string,float[]> encode)
    {
        stage = "build index";
        if (action is "init" or "build" or "rollback" or "evaluate")
        {
            var counts = store.Build(contract, encode);
            Console.WriteLine($"reused={counts.Reused} built={counts.Built}");
        }
        stage = "validate current catalog and compatible index; rebuild on mismatch";
        var rows = store.Read(contract, encode == null ? 0 : 384);
        Console.WriteLine($"model={model} documents={rows.DistinctBy(r => r.Source.Id).Count()} chunks={rows.Length} contract={contract}");
        if (action == "evaluate")
        {
            stage = "held-out evaluation";
            Search.Evaluate(rows, encode);
            stage = "revision lifecycle";
            Tests.Lifecycle(store, contract, encode, lexical);
        }
        if (action == "search")
        {
            stage = "synthetic probe";
            var probe = Fixtures.HeldOut()[int.Parse(args[5]) - 1];
            Console.WriteLine(probe.Text);
            var result = Search.Rank(rows, probe.Text, encode).Single(r => r.Method == method);
            if (threshold.HasValue) result = result with { Floor = threshold.Value };
            Console.WriteLine(FormattableString.Invariant($"method={method} threshold={result.Floor}"));
            if (!result.Accepted) Console.WriteLine("abstain");
            else foreach (var hit in result.Hits.Where(h => h.Score >= result.Floor).Take(5))
                Console.WriteLine(FormattableString.Invariant($"{hit.Source.Id} rev={hit.Source.Revision} part={hit.Source.Part} score={hit.Score:F4} {hit.Source.Text}"));
        }
    }

    if (model == "lexical") Run(lexical, null);
    else
    {
        stage = "local MiniLM initialization";
        string dir = AppContext.BaseDirectory;
        var graph = File.ReadAllBytes(Path.Combine(dir, model == "compact" ? "minilm-avx2.onnx" : "minilm.onnx"));
        string vocab = Path.Combine(dir,"vocab.txt");
        var native = NativeLibrary.Load(Path.Combine(dir,"onnxruntime.dll"));
        NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
            name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
        var env = OrtEnv.Instance();
        env.DisableTelemetryEvents();
        if (env.GetVersionString() != "1.28.3") throw new InvalidDataException();
        using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
        options.AppendExecutionProvider_CPU();
        using var session = new InferenceSession(graph, options);
        var encode = Retrieval.Encoder(session, File.ReadAllLines(vocab));
        string contract = Store.Hash(new { lexical, model, encoderSource = args[6], runtime = "1.28.3/CPU/384/mean/L2",
            graph = Convert.ToHexString(SHA256.HashData(graph)), vocab = Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(vocab))) });
        Run(contract, encode);
    }
    if (action == "init")
    {
        stage = "publish initialized store";
        store.Dispose(); // Release the Windows lease before moving the validated directory.
        Directory.Move(working, root);
    }
    return 0;
}
catch (Exception ex)
{
    Console.Error.WriteLine($"BLOCKED: {stage} ({ex.GetType().Name})");
    return 2;
}
