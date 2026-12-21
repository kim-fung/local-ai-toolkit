using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;

internal static class Program
{
    const int Side = 224, Pixels = Side * Side;
    enum Variant { Clean, Bgr, DownRight8, Left32, BlackSquare, Noise24 }

    static byte[] Noise(byte[] source = null)
    {
        uint state = 8;
        var result = new byte[Pixels * 3];
        for (int i = 0; i < result.Length; i++)
        {
            state = unchecked(1664525u * state + 1013904223u);
            int value = (int)(state >> 24);
            result[i] = (byte)(source == null ? value : Math.Clamp(source[i] + value % 49 - 24, 0, 255));
        }
        return result;
    }

    static byte[] Gray() => Enumerable.Repeat((byte)128, Pixels * 3).ToArray();
    static int Offset(int x, int y) => 3 * (y * Side + x);

    static byte[] Transform(byte[] rgb, Variant variant)
    {
        if (variant == Variant.Clean) return rgb;
        if (variant == Variant.Noise24) return Noise(rgb);
        var output = Gray();
        for (int y = 0; y < Side; y++)
        for (int x = 0; x < Side; x++)
        {
            int i = Offset(x, y);
            switch (variant)
            {
                case Variant.Bgr:
                    output[i] = rgb[i+2];
                    output[i+1] = rgb[i+1];
                    output[i+2] = rgb[i];
                    break;
                case Variant.DownRight8:
                    if (x >= 8 && y >= 8) Array.Copy(rgb, Offset(x-8, y-8), output, i, 3);
                    break;
                case Variant.Left32:
                    if (x+32 < Side) Array.Copy(rgb, Offset(x+32, y), output, i, 3);
                    break;
                case Variant.BlackSquare:
                    if (x >= 72 && x < 152 && y >= 72 && y < 152) Array.Clear(output, i, 3);
                    else Array.Copy(rgb, i, output, i, 3);
                    break;
                default: throw new ArgumentException();
            }
        }
        return output;
    }

    static int[] Rank(float[] logits) => Enumerable.Range(0, logits.Length)
        .OrderByDescending(i => logits[i]).ThenBy(i => i).ToArray();

    static void SelfTest()
    {
        Vision.SelfTest();
        foreach (int channels in new[] { 1, 4 })
        {
            try { Vision.Prepare(new byte[channels * Pixels]); }
            catch (ArgumentException) { continue; }
            throw new InvalidDataException("Wrong channel count accepted");
        }
        var ppm = "P6\n224 224\n255\n"u8.ToArray().Concat(Gray()).ToArray();
        Vision.DecodePpm(ppm);
        ppm[1] = (byte)'3';
        try { Vision.DecodePpm(ppm); throw new InvalidOperationException("Damaged P6 accepted"); }
        catch (InvalidDataException) { }

        var rgb = Gray();
        rgb[0] = 1; rgb[1] = 50; rgb[2] = 254;
        rgb[Offset(32, 0)] = 42;
        var right = Transform(rgb, Variant.DownRight8);
        var left = Transform(rgb, Variant.Left32);
        var square = Transform(rgb, Variant.BlackSquare);
        if (!Transform(rgb, Variant.Bgr)[..3].SequenceEqual(new byte[] {254,50,1}) ||
            right[0] != 128 || right[Offset(8,8)] != 1 || left[0] != 42 || left[Offset(192,0)] != 128 ||
            square[Offset(72,72)] != 0 || square[Offset(151,151)+2] != 0 || square.Count(b => b == 0) != 80*80*3 ||
            !Noise()[..3].SequenceEqual(new byte[] {61,1,76}) ||
            !Transform(rgb, Variant.Noise24)[..3].SequenceEqual(new byte[] {0,27,255}) ||
            !Rank(new float[] {2,3,2}).SequenceEqual(new[] {1,0,2})) throw new InvalidDataException();
    }

    static int Evaluate(InferenceSession session, string[] labels)
    {
        int clean = 0, retained = 0, modified = 0;
        int Probe(string name, byte[] rgb, int[] targets = null, int reference = -1)
        {
            var scores = Vision.Scores(session, rgb);
            var repeat = Vision.Scores(session, rgb);
            var order = Rank(scores);
            int winner = order[0];
            var top = order.Take(5).ToArray();
            if (scores.Where((v,i) => Math.Abs((double)v - repeat[i]) > 1e-4).Any() ||
                !top.SequenceEqual(Rank(repeat).Take(5))) throw new InvalidDataException("Repeatability");
            double total = scores.Sum(v => Math.Exp((double)v - scores[winner]));
            double weight = 1 / total;
            string result;
            if (targets == null) result = weight >= 0.5 ? "unscored FLAG" : "unscored";
            else
            {
                int rank = Array.FindIndex(order, targets.Contains) + 1;
                if (rank == 0) throw new InvalidDataException();
                int target = order[rank-1];
                double targetWeight = Math.Exp((double)scores[target] - scores[winner]) / total;
                result = FormattableString.Invariant($"rank={rank} target={target} targetSoftmax={100*targetWeight:F4}% top1={(rank == 1 ? "hit" : "MISS")} top5={(rank <= 5 ? "hit" : "MISS")}");
                if (reference < 0) clean += rank <= 5 ? 1 : 0;
                else
                {
                    modified++;
                    retained += rank <= 5 ? 1 : 0;
                    result += $" changed={winner != reference}";
                }
            }
            Console.WriteLine(FormattableString.Invariant($"{name} [{string.Join(',',top)}] {labels[winner]} softmax={100*weight:F4}% {result}"));
            return winner;
        }

        foreach (string name in new[] {"clock", "ball"})
        {
            var original = Vision.Fixture(name);
            int[] targets = name == "clock" ? new[] {409,892} : new[] {852};
            int reference = Probe(name + "/Clean", original, targets);
            foreach (var variant in Enum.GetValues<Variant>().Where(v => v != Variant.Clean))
                Probe($"{name}/{variant}", Transform(original, variant), targets, reference);
        }
        Probe("stripes", Vision.Fixture("stripes"));
        Probe("gray", Gray());
        Probe("random", Noise());
        Console.WriteLine($"Top five: clean={clean}/2 modified={retained}/{modified} stress goal={(retained == 10 ? "met" : "MISSED")}");
        return clean == 2 && modified == 10 ? 0 : 1;
    }

    static int Main(string[] args)
    {
        if (args.Length != 1 || args[0] is not ("infer" or "selftest")) return 2;
        string stage = "input and ranking controls";
        try
        {
            SelfTest();
            Console.WriteLine("PASS: preprocessing, malformed inputs, transforms and ranking");
            if (args[0] == "selftest") return 0;
            stage = "verified assets";
            string root = AppContext.BaseDirectory;
            var labels = File.ReadAllLines(Path.Combine(root, "synset.txt"));
            if (labels.Length != 1000 || labels.Any(s => string.IsNullOrWhiteSpace(s) || s.Any(char.IsControl)))
                throw new InvalidDataException();
            var graph = File.ReadAllBytes(Path.Combine(root, "mobilenetv2-12.onnx"));
            stage = "runtime initialization";
            var native = NativeLibrary.Load(Path.Combine(root, "onnxruntime.dll"));
            NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
                name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
            var env = OrtEnv.Instance();
            env.DisableTelemetryEvents();
            if (env.GetVersionString() != "1.28.3") { Console.WriteLine("BLOCKED: require ORT 1.28.3"); return 2; }
            using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
            options.AppendExecutionProvider_CPU();
            using var session = new InferenceSession(graph, options);
            stage = "scoring and repeatability";
            Console.WriteLine("MobileNetV2 | ORT 1.28.3 CPU requested | synthetic only; softmax is uncalibrated");
            return Evaluate(session, labels);
        }
        catch (Exception e)
        {
            Console.Error.WriteLine($"FAIL: {stage} ({e.GetBaseException().GetType().Name})");
            return 1;
        }
    }
}
