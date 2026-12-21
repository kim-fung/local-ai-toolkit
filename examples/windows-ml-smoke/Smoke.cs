using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;

if (args is not ["--run-local"]) return 2;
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

using var session = new InferenceSession(Convert.FromHexString(hex.Replace(" ", "")));
using var options = new RunOptions();
float[] Add(float[] left, float[] right)
{
    using var a = OrtValue.CreateTensorValueFromMemory(left, [left.Length]);
    using var b = OrtValue.CreateTensorValueFromMemory(right, [right.Length]);
    using var result = session.Run(options, new Dictionary<string, OrtValue> { ["a"] = a, ["b"] = b }, ["c"]);
    return result.Single().GetTensorDataAsSpan<float>().ToArray();
}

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
