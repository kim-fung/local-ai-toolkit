using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Microsoft.ML.OnnxRuntime;

internal static class Vision
{
    const int Side = 224;
    const int Pixels = Side * Side;
    const int Classes = 1000;

    // The application accepts this single, bounded PPM representation. No decoder plug-ins.
    public static byte[] DecodePpm(byte[] file)
    {
        ReadOnlySpan<byte> header = "P6\n224 224\n255\n"u8;
        if (file.Length != header.Length + Pixels*3 || !file.AsSpan().StartsWith(header))
            throw new InvalidDataException("Invalid P6 fixture");
        return file[header.Length..];
    }

    public static void Classify(InferenceSession session, string[] labels, byte[] rgb)
    {
        if (labels.Length != Classes) throw new InvalidDataException();
        foreach(var (i,p) in TopFive(Scores(session,rgb)))
            Console.WriteLine(FormattableString.Invariant($"[{i}] {labels[i]} softmax={p*100:F4}%"));
    }

    public static float[] Prepare(byte[] rgb)
    {
        ArgumentNullException.ThrowIfNull(rgb);
        if (rgb.Length != 3 * Pixels)
            throw new ArgumentException("Expected exactly 224 x 224 packed RGB pixels.", nameof(rgb));

        var planes = new float[3 * Pixels];
        for (int i = 0; i < Pixels; i++)
        {
            planes[i] = (rgb[3 * i] / 255f - 0.485f) / 0.229f;
            planes[Pixels + i] = (rgb[3 * i + 1] / 255f - 0.456f) / 0.224f;
            planes[2 * Pixels + i] = (rgb[3 * i + 2] / 255f - 0.406f) / 0.225f;
        }
        return planes;
    }

    static string TensorName(IReadOnlyDictionary<string, NodeMetadata> ports, params int[] shape)
    {
        if (ports.Count != 1)
            throw new InvalidDataException("MobileNetV2 requires one input and one output.");
        var port = ports.Single();
        var meta = port.Value;
        if (!meta.IsTensor || meta.ElementType != typeof(float) || meta.Dimensions.Length != shape.Length + 1 ||
            meta.Dimensions[0] is not (1 or -1) || !meta.Dimensions.Skip(1).SequenceEqual(shape))
            throw new InvalidDataException("Expected float32 [N,3,224,224] input and [N,1000] output for batch one.");
        return port.Key;
    }

    static void Validate(float[] logits)
    {
        if (logits.Length != Classes || !logits.All(float.IsFinite))
            throw new InvalidDataException("Expected 1000 finite MobileNetV2 logits.");
    }

    public static float[] Scores(InferenceSession session, byte[] rgb)
    {
        ArgumentNullException.ThrowIfNull(session);
        var data = Prepare(rgb);
        string input = TensorName(session.InputMetadata, 3, Side, Side);
        string output = TensorName(session.OutputMetadata, Classes);
        using var options = new RunOptions();
        using var image = OrtValue.CreateTensorValueFromMemory(data, new long[] { 1, 3, Side, Side });
        using var result = session.Run(options, new Dictionary<string, OrtValue> { [input] = image }, new[] { output });
        var outputTensor = result.Single();
        if (!outputTensor.GetTensorTypeAndShape().Shape.SequenceEqual(new long[] { 1, Classes }))
            throw new InvalidDataException("Unexpected classifier result shape.");
        var logits = outputTensor.GetTensorDataAsSpan<float>().ToArray();
        Validate(logits);
        return logits;
    }

    static IEnumerable<(int Index, double Probability)> TopFive(float[] logits)
    {
        double max = logits.Max();
        double total = logits.Sum(value => Math.Exp(value - max));
        foreach (int i in Enumerable.Range(0, Classes).OrderByDescending(i => logits[i]).ThenBy(i => i).Take(5))
            yield return (i, Math.Exp(logits[i] - max) / total);
    }

    static byte[] Draw(Func<int, int, (int R, int G, int B)> pixel)
    {
        var rgb = new byte[3 * Pixels];
        int offset = 0;
        for (int y = -Side / 2; y < Side / 2; y++)
        for (int x = -Side / 2; x < Side / 2; x++)
        {
            var color = pixel(x, y);
            rgb[offset++] = checked((byte)color.R);
            rgb[offset++] = checked((byte)color.G);
            rgb[offset++] = checked((byte)color.B);
        }
        return rgb;
    }

    static (int, int, int) Clock(int x, int y)
    {
        int radius2 = x * x + y * y;
        if (radius2 > 101 * 101) return (171, 186, 194);
        if (radius2 > 92 * 92) return (48, 42, 39);
        // Twelve hour marks, with hands pointing near ten and two.
        double angle = Math.Atan2(y, x);
        if ((radius2 > 76 * 76 && Math.Cos(12 * angle) > 0.94) ||
            (x >= -43 && x <= 0 && Math.Abs(2 * y - x) <= 8) ||
            (x >= 0 && x <= 63 && Math.Abs(2 * y + x) <= 5)) return (24, 24, 24);
        if (radius2 < 36 || (Math.Abs(x) <= 1 && y > 0 && y < 72)) return (191, 34, 30);
        return (252, 249, 235);
    }

    static (int, int, int) TennisBall(int x, int y)
    {
        int depth2 = 86 * 86 - x * x - y * y;
        if (depth2 < 0) return (35, 99, 146);
        int light = (int)((2 * Math.Sqrt(depth2) - x - y + 130) / 4);
        if (Math.Abs(Math.Abs(x) - 45 - y * y / 90) < 4) return (160 + light, 160 + light, 150 + light);
        return (126 + light, 159 + light, 23 + light / 2);
    }

    static (int, int, int) Stripes(int x, int y)
    {
        double wave = x + 19 * Math.Sin(y / 37.0 + x / 52.0);
        return Math.Sin(wave / 5) > 0 ? (22, 20, 19) : (237, 234, 221);
    }

    public static byte[] Fixture(string name) => name switch
    {
        "clock" => Draw(Clock),
        "ball" => Draw(TennisBall),
        "stripes" => Draw(Stripes),
        _ => throw new ArgumentException("Unknown synthetic fixture.", nameof(name))
    };

    public static void Run(InferenceSession session, string[] labels)
    {
        ArgumentNullException.ThrowIfNull(labels);
        if (labels.Length != Classes || labels.Any(s => string.IsNullOrWhiteSpace(s) || s.Any(char.IsControl)))
            throw new ArgumentException("Expected 1000 single-line ImageNet labels.", nameof(labels));

        Console.WriteLine("Synthetic drawings are outside the training domain. Softmax percentages can be misleading.");
        int positiveHits = 0;
        void Show(string name, byte[] rgb, params int[] targets)
        {
            var logits = Scores(session, rgb);
            Console.WriteLine(name);
            var top = TopFive(logits).ToArray();
            foreach (var (i, probability) in top)
                Console.WriteLine(FormattableString.Invariant($"  [{i,3}] logit={logits[i]:G7} softmax={100 * probability:F4}% {labels[i]}"));
            if (targets.Length > 0)
            {
                bool hit = top.Any(t => targets.Contains(t.Index));
                if (hit) positiveHits++;
                Console.WriteLine($"  expected={string.Join(',', targets)} top1={targets.Contains(top[0].Index)} top5={hit}");
            }
            else
                Console.WriteLine("  Texture-only control: no animal present. A classifier must still rank a class.");
        }
        Show("Analog wall clock", Fixture("clock"), 409, 892);
        Show("Tennis ball", Fixture("ball"), 852);
        Show("Zebra stripes", Fixture("stripes"));
        Console.WriteLine($"Drawing regression top-5: {positiveHits}/2");
        if (positiveHits != 2) throw new InvalidDataException("Drawing regression");
    }

    public static void SelfTest()
    {
        static void Reject<T>(Action action) where T : Exception
        {
            try { action(); }
            catch (T) { return; }
            throw new InvalidOperationException("Vision accepted invalid data.");
        }

        var rgb = new byte[150528];
        Reject<InvalidDataException>(() => DecodePpm(new byte[150543]));
        Reject<InvalidDataException>(() => DecodePpm("P6\n224 224\n255\n"u8.ToArray()));
        rgb[0] = 255;
        rgb[2] = 128;
        rgb[3] = 32;
        rgb[4] = 64;
        rgb[5] = 192;
        rgb[^2] = 255;
        var data = Prepare(rgb);
        void CheckPixel(int i, float r, float g, float b)
        {
            if (!(Math.Abs(data[i] - r) < 1e-6f && Math.Abs(data[50176 + i] - g) < 1e-6f &&
                Math.Abs(data[100352 + i] - b) < 1e-6f))
                throw new InvalidOperationException("Vision RGB normalization or layout mismatch.");
        }
        CheckPixel(0, 2.2489083f, -2.0357143f, 0.4264924f);
        CheckPixel(1, -1.5699118f, -0.9152661f, 1.5419608f);
        CheckPixel(50175, -2.1179039f, 2.4285714f, -1.8044444f);
        Reject<ArgumentException>(() => Prepare(new byte[150527]));
        Reject<ArgumentException>(() => Prepare(new byte[150529]));
        Reject<InvalidDataException>(() => Validate(new float[999]));
        Reject<InvalidDataException>(() => Validate(new float[1001]));

        var logits = new float[1000];
        foreach (float bad in new[] { float.NaN, float.PositiveInfinity, float.NegativeInfinity })
        {
            logits[^1] = bad;
            Reject<InvalidDataException>(() => Validate(logits));
        }
        Array.Fill(logits, 1000f);
        logits[999] = 1001f;
        Validate(logits);
        var top = TopFive(logits).ToArray();
        if (!top.Select(t => t.Index).SequenceEqual(new[] { 999, 0, 1, 2, 3 }) ||
            !(Math.Abs(top[0].Probability - Math.E / (999 + Math.E)) < 1e-12))
            throw new InvalidOperationException("Vision ranking or softmax mismatch.");
    }
}
