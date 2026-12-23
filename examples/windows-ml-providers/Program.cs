using System.Diagnostics;
using Microsoft.ML.OnnxRuntime;
using Microsoft.Windows.AI.MachineLearning;

const string Usage = "Usage: Providers [--prefer npu|gpu|cpu] [--include-software]";
string preferred = "npu";
bool includeSoftware = false, probe = false;
for (int i = 0; i < args.Length; i++)
{
    if (args[i] == "--include-software") includeSoftware = true;
    else if (args[i] == "--probe") probe = true;
    else if (args[i] == "--prefer" && i + 1 < args.Length && args[i + 1] is ("npu" or "gpu" or "cpu")) preferred = args[++i];
    else { Console.Error.WriteLine(Usage); return 2; }
}

try
{
    // Registers providers already on this PC. EnsureReadyAsync and
    // EnsureAndRegisterCertifiedAsync can download, so they are not used here.
    var catalog = ExecutionProviderCatalog.GetDefault();
    var providers = catalog?.FindAllProviders() ?? [];
    Console.WriteLine($"Windows ML providers for this PC: {providers.Length}");
    foreach (var provider in providers) Console.WriteLine($"  {provider.Name}: {provider.ReadyState}");
    if (catalog is not null) await catalog.RegisterCertifiedAsync();
}
catch (Exception e) { Console.WriteLine($"Provider catalog unavailable, continuing without it: {e.Message}"); }

try
{
    var env = OrtEnv.Instance();
    var devices = env.GetEpDevices();
    Console.WriteLine("Devices ONNX Runtime can use:");
    foreach (var device in devices)
        Console.WriteLine($"  {device.EpName} on {device.HardwareDevice.Type}{(IsSoftware(device) ? " (software only)" : "")}");

    if (preferred != "cpu")
    {
        var type = preferred == "npu" ? OrtHardwareDeviceType.NPU : OrtHardwareDeviceType.GPU;
        // Takes the first match. A real app should let people choose when there are several.
        var device = devices.FirstOrDefault(d => d.HardwareDevice.Type == type && (includeSoftware || !IsSoftware(d)));
        if (device is null) Console.WriteLine($"No usable {type}.");
        else if (!probe && !await Probe(args)) Console.WriteLine($"{device.EpName} on {type} failed its test run.");
        else
        {
            using var options = new SessionOptions();
            options.AppendExecutionProvider(env, [device], new Dictionary<string, string>());
            Run(options, $"{device.EpName} on {type}");
            return 0;
        }
        if (probe) return 1;
        Console.WriteLine("Using the CPU instead.");
    }
    using var cpu = new SessionOptions();
    Run(cpu, "CPU");
    return 0;
}
catch (Exception e) { Console.Error.WriteLine($"Windows ML failed: {e.Message}"); return 1; }

// The adapter Windows offers when there is no real GPU.
static bool IsSoftware(OrtEpDevice device) =>
    device.HardwareDevice.VendorId == 0x1414 && device.HardwareDevice.DeviceId == 0x8C;

// A driver fault can end the process without an exception, so try the device in a child process first.
static async Task<bool> Probe(string[] args)
{
    var start = new ProcessStartInfo(Environment.ProcessPath!) { RedirectStandardOutput = true, RedirectStandardError = true };
    foreach (var arg in args) start.ArgumentList.Add(arg);
    start.ArgumentList.Add("--probe");
    using var child = Process.Start(start)!;
    var output = Task.WhenAll(child.StandardOutput.ReadToEndAsync(), child.StandardError.ReadToEndAsync());
    using var limit = new CancellationTokenSource(TimeSpan.FromSeconds(60));
    try { await child.WaitForExitAsync(limit.Token); }
    catch (OperationCanceledException) { child.Kill(true); return false; }
    await output;
    return child.ExitCode == 0;
}

static void Run(SessionOptions options, string label)
{
    // A tiny ONNX model that adds two pairs of numbers. For your own: new InferenceSession(path, options).
    byte[] model = Convert.FromHexString((
        "0808 3A46 0A0E 0A0161 0A0162 120163 2203416464 120167" +
        "5A0F 0A0161 120A0A08080112040A020802" +
        "5A0F 0A0162 120A0A08080112040A020802" +
        "620F 0A0163 120A0A08080112040A020802" +
        "4202100D").Replace(" ", ""));
    using var session = new InferenceSession(model, options);
    using var a = OrtValue.CreateTensorValueFromMemory<float>([7, 3], [2]);
    using var b = OrtValue.CreateTensorValueFromMemory<float>([-2, 4], [2]);
    using var run = new RunOptions();
    using var results = session.Run(run, new Dictionary<string, OrtValue> { ["a"] = a, ["b"] = b }, ["c"]);
    var sum = results[0].GetTensorDataAsSpan<float>();
    if (!sum.SequenceEqual([5f, 7f])) throw new InvalidOperationException("Unexpected result");
    Console.WriteLine($"Ran with {label}: 7 + -2 = {sum[0]}, 3 + 4 = {sum[1]}");
}
