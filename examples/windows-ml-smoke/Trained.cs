using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using Microsoft.ML.OnnxRuntime;

static class Trained
{
    // Synthetic map: integer coordinates for training, fractional coordinates for evaluation.
    record struct Point(float X, float Y);
    static readonly string[] Labels = ["WEST", "EAST", "NORTH"];
    static readonly (Point Location, int Class)[] HeldOut =
    [
        (new(0.5f, 2), 0), (new(6.5f, 2), 1), (new(3.5f, 6), 2),
        (new(3.25f, 1), 0), (new(3.75f, 1), 1), (new(1, 5.25f), 2)
    ];

    static Point[] Fit()
    {
        var training = from x in Enumerable.Range(0, 8)
                       from y in Enumerable.Range(0, 8)
                       select (X: x, Y: y, Class: y >= 4 ? 2 : x < 4 ? 0 : 1);
        return training.GroupBy(p => p.Class).OrderBy(g => g.Key)
            .Select(g => new Point((float)g.Average(p => p.X), (float)g.Average(p => p.Y))).ToArray();
    }

    // Minimal onnx.proto writer: one-byte tags, small positive integers and length-delimited fields.
    static byte[] Field(byte tag, params byte[] data)
    {
        if (data.Length >= 16384) throw new ArgumentOutOfRangeException();
        if (data.Length < 128) return [tag, (byte)data.Length, ..data];
        return [tag, (byte)((data.Length & 127) | 128), (byte)(data.Length >> 7), ..data];
    }

    static byte[] Text(byte tag, string value) => Field(tag, Encoding.ASCII.GetBytes(value));

    static byte[] Model(Point[] centers, byte ir)
    {
        // TensorProto: dims, FLOAT, name and little-endian raw_data on Windows x64.
        static byte[] Initializer(string name, byte rows, IEnumerable<float> values) =>
            Field(0x2A, [8, rows, 8, 3, 16, 1, ..Text(0x42, name),
                ..Field(0x4A, values.SelectMany(v => BitConverter.GetBytes(v)).ToArray())]);
        static byte[] Port(byte tag, string name, byte columns) =>
            Field(tag, [..Text(10, name), ..Field(18, Field(10, [8, 1,
                ..Field(18, 10, 2, 8, 1, 10, 2, 8, columns)]))]);

        // -||p-c||² + ||p||² = 2p·c - ||c||². The omitted term is common to all classes.
        var weights = centers.Select(c => 2*c.X).Concat(centers.Select(c => 2*c.Y));
        var bias = centers.Select(c => -(c.X*c.X + c.Y*c.Y));
        var node = Field(10, [..Text(10, "xy"), ..Text(10, "W"), ..Text(10, "B"),
            ..Text(18, "scores"), ..Text(34, "Gemm")]);
        var graph = Field(0x3A, [..node, ..Text(18, "regions"), ..Initializer("W", 2, weights),
            ..Initializer("B", 1, bias), ..Port(0x5A, "xy", 2), ..Port(0x62, "scores", 3)]);
        return [8, ir, 40, 1, ..graph, 66, 2, 16, 13]; // model version 1, opset 13
    }

    static bool Matches(KeyValuePair<string, NodeMetadata> port, string name, int width) =>
        port.Key == name && port.Value.IsTensor && port.Value.ElementType == typeof(float) &&
        port.Value.Dimensions.SequenceEqual(new[] { 1, width });

    static void Reject(Action action, string diagnostic)
    {
        try { action(); }
        catch (OnnxRuntimeException e) when (e.Message.Contains(diagnostic, StringComparison.Ordinal)) { return; }
        throw new InvalidOperationException();
    }

    public static int Run()
    {
        var version = OrtEnv.Instance().GetVersionString();
        if (version != "1.28.3")
        {
            Console.WriteLine("BLOCKED: expected ORT 1.28.3");
            return 2;
        }
        var centers = Fit();
        var bytes = Model(centers, 8);
        var timer = Stopwatch.StartNew();
        using var session = new InferenceSession(bytes);
        var startup = timer.Elapsed.TotalMilliseconds;
        if (session.ModelMetadata.Version != 1 || session.ModelMetadata.GraphName != "regions" ||
            !Matches(session.InputMetadata.Single(), "xy", 2) || !Matches(session.OutputMetadata.Single(), "scores", 3))
            throw new InvalidOperationException();

        using var options = new RunOptions();
        float[] Predict(float[] values)
        {
            using var xy = OrtValue.CreateTensorValueFromMemory(values, [1, values.Length]);
            using var result = session.Run(options, new Dictionary<string, OrtValue> { ["xy"] = xy }, ["scores"]);
            return result.Single().GetTensorDataAsSpan<float>().ToArray();
        }

        var report = new List<string>();
        float[] baseline = [];
        double first = 0;
        foreach (var (p, expected) in HeldOut)
        {
            timer.Restart();
            var scores = Predict([p.X, p.Y]);
            if (report.Count == 0)
            {
                first = timer.Elapsed.TotalMilliseconds;
                baseline = scores;
            }
            if (scores.Length != centers.Length) throw new InvalidOperationException();
            for (int i = 0; i < centers.Length; i++)
            {
                float dx = p.X - centers[i].X, dy = p.Y - centers[i].Y;
                if (scores[i] != p.X*p.X + p.Y*p.Y - (dx*dx + dy*dy)) throw new InvalidOperationException();
            }
            int winner = Array.IndexOf(scores, scores.Max());
            if (winner != expected) throw new InvalidOperationException();
            report.Add(FormattableString.Invariant($"{p.X},{p.Y},{scores[0]},{scores[1]},{scores[2]},{Labels[winner]}"));
        }
        var probe = HeldOut[0].Location;
        timer.Restart();
        for (int i = 0; i < 100; i++)
            if (!Predict([probe.X, probe.Y]).SequenceEqual(baseline)) throw new InvalidOperationException();
        var warm = timer.Elapsed.TotalMilliseconds;

        // Measure model error separately from export/runtime parity. These quarter-offset
        // coordinates never occur in the training grid or the six hand-picked checks.
        int[] confusion = new int[9];
        for (int row = 0; row < 14; row++)
        for (int column = 0; column < 14; column++)
        {
            float x = (2*column+1)/4f, y = (2*row+1)/4f;
            int truth = row >= 7 ? 2 : column >= 7 ? 1 : 0;
            var scores = Predict([x,y]);
            int winner = Array.IndexOf(scores, scores.Max());
            confusion[3*truth + winner]++;
        }

        Reject(() => Predict([1]), "Got invalid dimensions for input: xy");
        Reject(() => Predict([1, 2, 3]), "Got invalid dimensions for input: xy");
        Reject(() => { using var incompatible = new InferenceSession(Model(centers, 99)); }, "Unsupported model IR version: 99");
        Console.WriteLine($"PASS: ORT {version} IR 8 opset 13 regions v1 xy FLOAT[1,2] -> scores FLOAT[1,3]");
        Console.WriteLine("x,y,west,east,north,label");
        foreach (var line in report) Console.WriteLine(line);
        Console.WriteLine("PASS: 64 training points; 6 held out; rejected widths 1 and 3 and IR 99");
        Console.WriteLine($"challenge actual-by-predicted WEST,EAST,NORTH: {string.Join(',',confusion)}");
        Console.WriteLine(FormattableString.Invariant($"ms session={startup:F6} first={first:F6} warm100Total={warm:F6}"));
        return 0;
    }
}
