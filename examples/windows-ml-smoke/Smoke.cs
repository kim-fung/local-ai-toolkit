using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;

if (args.Length is < 1 or > 2 || args[0] != "--run-local") return 2;
var orders = new List<int[]>();
var swatches = new List<byte[]>();
const string classify = "--classify=";
bool train = args.Length == 2 && args[1] == "--train";
if (args.Length == 2 && args[1].StartsWith(classify, StringComparison.Ordinal))
{
    var colors = args[1][classify.Length..].Split(';');
    if (colors.Length > 100)
    {
        Console.WriteLine("FAIL: maximum 100 swatches");
        return 1;
    }
    foreach (var color in colors)
    {
        if (color.Length != 6 || !color.All(Uri.IsHexDigit))
        {
            Console.WriteLine($"FAIL: swatch {swatches.Count + 1} requires six hex digits RRGGBB");
            return 1;
        }
        swatches.Add(Convert.FromHexString(color));
    }
}
else if (args.Length == 2 && !train)
{
    const string prefix = "--batch=";
    if (!args[1].StartsWith(prefix, StringComparison.Ordinal)) return 2;
    var rows = args[1][prefix.Length..].Split(';');
    if (rows.Length > 100)
    {
        Console.WriteLine("FAIL: maximum 100 orders");
        return 1;
    }
    foreach (var row in rows)
    {
        var fields = row.Split(',');
        var order = new int[4];
        if (fields.Length != 4)
        {
            Console.WriteLine($"FAIL: order {orders.Count + 1} requires stockA,stockB,requestA,requestB");
            return 1;
        }
        for (int i = 0; i < fields.Length; i++)
        {
            if (!int.TryParse(fields[i], NumberStyles.None, CultureInfo.InvariantCulture, out order[i]) || order[i] > 1000000)
            {
                Console.WriteLine($"FAIL: order {orders.Count + 1} field {i + 1} requires digits in range 0..1000000");
                return 1;
            }
        }
        orders.Add(order);
    }
}
try
{
    var native = NativeLibrary.Load(Path.Combine(AppContext.BaseDirectory, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll"
            ? native
            : IntPtr.Zero);
    OrtEnv.Instance().DisableTelemetryEvents();
}
catch (Exception e)
{
    Console.WriteLine($"BLOCKED: runtime initialization ({e.GetBaseException().GetType().Name})");
    return 2;
}

// Hand-encoded onnx.proto: IR 8, graph g (70 bytes), default-domain opset 13.
// Node Add(a,b)->c; three ValueInfoProto records describe FLOAT[2].
const string hex =
    "0808 3A46" +
    "0A0E 0A0161 0A0162 120163 2203416464 120167" +
    "5A0F 0A0161 120A0A08080112040A020802" +
    "5A0F 0A0162 120A0A08080112040A020802" +
    "620F 0A0163 120A0A08080112040A020802" +
    "4202100D";

try
{
    if (train) return Trained.Run();
    if (swatches.Count > 0) return Classify(swatches);
    using var session = new InferenceSession(Convert.FromHexString(hex.Replace(" ", "")));
    using var options = new RunOptions();
    float[] Add(float[] left, float[] right)
    {
        using var a = OrtValue.CreateTensorValueFromMemory(left, [left.Length]);
        using var b = OrtValue.CreateTensorValueFromMemory(right, [right.Length]);
        using var result = session.Run(options, new Dictionary<string, OrtValue> { ["a"] = a, ["b"] = b }, ["c"]);
        return result.Single().GetTensorDataAsSpan<float>().ToArray();
    }

    if (orders.Count > 0) return ProcessOrders(Add);

    void Check(float[] actual, float[] expected)
    {
        if (!actual.SequenceEqual(expected)) throw new InvalidOperationException("Incorrect Add output");
        Console.WriteLine($"PASS: {string.Join(",", actual)}");
    }
    Check(Add([1, 2], [4, 5]), [5, 7]);
    Check(Add([-4, 2], [1, -2]), [-3, 0]);
    try { Add([1], [4, 5]); }
    catch (OnnxRuntimeException e) when (e.Message.Contains("Got invalid dimensions for input: a"))
    {
        Console.WriteLine("PASS: rejected malformed shape");
        return 0;
    }
    Console.Error.WriteLine("FAIL: accepted malformed shape");
    return 1;
}
catch (Exception e)
{
    Console.Error.WriteLine($"FAIL: inference ({e.GetBaseException().GetType().Name})");
    return 1;
}

static int Classify(List<byte[]> swatches)
{
    // IR 8, opset 13: MatMul(x[1,3], w[3,3]) -> y[1,3], all FLOAT.
    const string graph =
        "0808 3A55" +
        "0A11 0A0178 0A0177 120179 22064D61744D756C 120167" +
        "5A13 0A0178 120E0A0C080112080A0208010A020803" +
        "5A13 0A0177 120E0A0C080112080A0208030A020803" +
        "6213 0A0179 120E0A0C080112080A0208010A020803" +
        "4202100D";
    using var session = new InferenceSession(Convert.FromHexString(graph.Replace(" ", "")));
    using var options = new RunOptions();
    float[] weights = [2, -1, -1, -1, 2, -1, -1, -1, 2];
    using var w = OrtValue.CreateTensorValueFromMemory(weights, [3, 3]);
    string[] labels = ["RED", "GREEN", "BLUE"];
    var report = new List<string> { "rgb,redScore,greenScore,blueScore,label" };
    foreach (var rgb in swatches)
    {
        var features = Array.ConvertAll(rgb, channel => channel / 256f);
        using var x = OrtValue.CreateTensorValueFromMemory(features, [1, 3]);
        using var result = session.Run(options, new Dictionary<string, OrtValue> { ["x"] = x, ["w"] = w }, ["y"]);
        var scores = result.Single().GetTensorDataAsSpan<float>();
        if (scores.Length != labels.Length) throw new InvalidOperationException();
        int winner = 0;
        for (int i = 0; i < scores.Length; i++)
        {
            if (!float.IsFinite(scores[i])) throw new InvalidOperationException();
            if (scores[i] > scores[winner]) winner = i;
        }
        report.Add(FormattableString.Invariant($"{Convert.ToHexString(rgb)},{scores[0]},{scores[1]},{scores[2]},{labels[winner]}"));
    }
    foreach (var line in report) Console.WriteLine(line);
    return 0;
}

int ProcessOrders(Func<float[], float[], float[]> add)
{
    var report = new List<string> { "order,balanceA,balanceB,decision" };
    foreach (var order in orders)
    {
        // All bounded counts and differences are exactly representable in FLOAT.
        var balances = add([order[0], order[1]], [-order[2], -order[3]]);
        if (balances.Length != 2 || balances[0] != order[0] - order[2] || balances[1] != order[1] - order[3])
        {
            Console.WriteLine($"FAIL: order {report.Count} returned incorrect balances");
            return 1;
        }
        var decision = balances[0] < 0 || balances[1] < 0 ? "HOLD" : "SHIP";
        report.Add(FormattableString.Invariant($"{report.Count},{(int)balances[0]},{(int)balances[1]},{decision}"));
    }
    foreach (var line in report) Console.WriteLine(line);
    return 0;
}
