using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;
using Microsoft.ML.OnnxRuntimeGenAI;

if (args.Length != 1 || args[0] != "smoke") return 2;
var root = AppContext.BaseDirectory;
var stage = "runtime";
try
{
    var ort = NativeLibrary.Load(Path.Combine(root, "onnxruntime.dll"));
    NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
        name is "onnxruntime" or "onnxruntime.dll" ? ort : IntPtr.Zero);
    var env = OrtEnv.Instance();
    env.DisableTelemetryEvents();
    if (env.GetVersionString() != "1.32.0") return 2;
    var genai = NativeLibrary.Load(Path.Combine(root, "onnxruntime-genai.dll"));
    NativeLibrary.SetDllImportResolver(typeof(Model).Assembly, (name, _, _) =>
        name is "onnxruntime-genai" or "onnxruntime-genai.dll" ? genai : IntPtr.Zero);
    using var handle = new OgaHandle();
    stage = "model";
    using var model = new Model(Path.Combine(root, "model"));
    stage = "tokenizer";
    using var tokenizer = new Tokenizer(model);
    const string prompt = "<|im_start|>system\nFollow the user's instructions. Be concise. Use only the facts given.<|im_end|>\n" +
        "<|im_start|>user\nWrite only the word MAPLE. No punctuation.<|im_end|>\n" +
        "<|im_start|>assistant\n<think>\n\n</think>\n\n";
    using var input = tokenizer.Encode(prompt);
    using var options = new GeneratorParams(model);
    options.SetSearchOption("do_sample", false);
    const int limit = 128;
    options.SetSearchOption("max_length", limit);
    stage = "generation";
    using var generator = new Generator(model, options);
    generator.AppendTokenSequences(input);
    int start = generator.GetSequence(0).Length;
    // This build stops without appending an EOS ID to the returned sequence.
    int beforeLast = start;
    while (!generator.IsDone())
    {
        beforeLast = generator.GetSequence(0).Length;
        generator.GenerateNextToken();
    }
    var sequence = generator.GetSequence(0);
    if (sequence.Length >= limit || sequence.Length != beforeLast || sequence.Length <= start ||
        tokenizer.Decode(sequence[start..]).Trim() != "MAPLE")
    {
        Console.Error.WriteLine("FAIL: incomplete or incorrect copy; output withheld");
        return 1;
    }
    Console.WriteLine($"PASS: direct GenAI, Qwen3 Medium, MAPLE ({start} input, {sequence.Length - start} output tokens; done below cap)");
    return 0;
}
catch (Exception e)
{
    Console.Error.WriteLine($"BLOCKED: {stage} ({e.GetBaseException().GetType().Name})");
    return 2;
}
