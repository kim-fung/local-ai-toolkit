using System.Diagnostics;
using Microsoft.ML.OnnxRuntime;
using Microsoft.Windows.AI.MachineLearning;

const string Usage = "Usage: Providers [--prefer npu|gpu|cpu] [--include-software] [--install] [--strict]";
string preferred = "npu";
bool includeSoftware = false, probe = false, install = false, strict = false;
for (int i = 0; i < args.Length; i++)
{
    if (args[i] == "--include-software") includeSoftware = true;
    else if (args[i] == "--probe") probe = true;
    else if (args[i] == "--install") install = true;
    else if (args[i] == "--strict") strict = true;
    else if (args[i] == "--prefer" && i + 1 < args.Length && args[i + 1] is ("npu" or "gpu" or "cpu")) preferred = args[++i];
    else { Console.Error.WriteLine(Usage); return 2; }
}

try
{
    // Missing providers are only downloaded with --install and a yes.
    var catalog = ExecutionProviderCatalog.GetDefault();
    var providers = catalog?.FindAllProviders() ?? [];
    Console.WriteLine($"Windows ML providers for this PC: {providers.Length}");
    foreach (var provider in providers) Console.WriteLine($"  {provider.Name}: {provider.ReadyState}");
    if (install)
    {
        var missing = providers.Where(p => p.ReadyState == ExecutionProviderReadyState.NotPresent && p.Certification == ExecutionProviderCertification.Certified).ToArray();
        if (missing.Length == 0) Console.WriteLine("Nothing to install.");
        foreach (var provider in missing)
        {
            Console.WriteLine($"Windows can download {provider.Name}. Its size is not given. License: https://learn.microsoft.com/windows/ai/new-windows-ml/third-party-notices");
            Console.Write("Install it? [y/N] ");
            if (Console.ReadLine()?.Trim() is not ("y" or "Y")) { Console.WriteLine("Skipped."); continue; }
            var result = await provider.EnsureReadyAsync();
            Console.WriteLine(result.Status == ExecutionProviderReadyResultState.Success ? "Installed." : $"Not installed: {result.DiagnosticText}");
        }
    }
    // An installed provider can still need preparing in each new process, including the test one.
    foreach (var provider in providers.Where(p => p.ReadyState == ExecutionProviderReadyState.NotReady && p.Certification == ExecutionProviderCertification.Certified))
    {
        var result = await provider.EnsureReadyAsync();
        if (result.Status != ExecutionProviderReadyResultState.Success) Console.WriteLine($"{provider.Name} could not be prepared: {result.DiagnosticText}");
        else Console.WriteLine($"  {provider.Name}: prepared for this run");
    }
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
            // Without this, ONNX Runtime can quietly run parts of a model on the CPU.
            if (strict) options.AddSessionConfigEntry("session.disable_cpu_ep_fallback", "1");
            Run(options, strict ? $"{device.EpName}, all on the {type}" : $"{device.EpName} on {type}, though parts may have used the CPU");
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
    // Under "dotnet Providers.dll" the process is dotnet itself, which needs the app's path.
    if (Path.GetFileNameWithoutExtension(Environment.ProcessPath) == "dotnet") start.ArgumentList.Add(typeof(Program).Assembly.Location);
    foreach (var arg in args.Where(a => a != "--install")) start.ArgumentList.Add(arg);
    start.ArgumentList.Add("--probe");
    using var child = Process.Start(start)!;
    var output = child.StandardOutput.ReadToEndAsync();
    var errors = child.StandardError.ReadToEndAsync();
    using var limit = new CancellationTokenSource(TimeSpan.FromSeconds(60));
    try { await child.WaitForExitAsync(limit.Token); }
    catch (OperationCanceledException) { child.Kill(true); return false; }
    await output;
    if (child.ExitCode != 0) Console.WriteLine($"Test process ended with 0x{child.ExitCode:X}. {(await errors).Trim()}");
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
