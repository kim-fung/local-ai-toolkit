using System;
using System.IO;
using System.Linq;
using System.Text.Json;
using Microsoft.ML.OnnxRuntime;

internal static class Classify
{
    static int Main(string[] args)
    {
        try
        {
            string root = AppContext.BaseDirectory;
            var labels = File.ReadAllLines(Path.Combine(root, "synset.txt"));
            if (labels.Length != 1000) throw new InvalidDataException();
            using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
            using var model = new InferenceSession(File.ReadAllBytes(Path.Combine(root, "mobilenetv2-12.onnx")), options);
            foreach (var file in Directory.EnumerateFiles(root, "*.rgb").Order())
            {
                if (File.Exists(args[0])) return 2;
                var scores = Vision.Scores(model, File.ReadAllBytes(file));
                var guesses = Enumerable.Range(0, scores.Length).OrderByDescending(i => scores[i])
                    .Take(5).Select(i => labels[i].Split(' ', 2)[1]).ToArray();
                File.WriteAllText(file + ".json", JsonSerializer.Serialize(guesses));
            }
            return 0;
        }
        catch (Exception e)
        {
            Console.Error.WriteLine($"MobileNet classification failed ({e.GetType().Name}). Index unchanged.");
            return 1;
        }
    }
}
