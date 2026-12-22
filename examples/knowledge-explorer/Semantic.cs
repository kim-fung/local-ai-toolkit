using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

static class Semantic
{
    public static async Task<Passage[]> Rank(Passage[] passages, string query)
    {
        if (passages.Length > 128) throw new InvalidDataException();
        string script = Path.GetFullPath("../../../semantic.ps1", AppContext.BaseDirectory);
        var info = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "PowerShell/7/pwsh.exe"))
        {
            ArgumentList = { "-NoProfile", "-NonInteractive", "-File", script },
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true
        };
        using var worker = Process.Start(info) ?? throw new IOException();
        using var limit = new CancellationTokenSource(TimeSpan.FromSeconds(45));
        try
        {
            var output = worker.StandardOutput.ReadToEndAsync();
            var errors = worker.StandardError.ReadToEndAsync();
            var json = JsonSerializer.Serialize(passages.Select(p => p.Text).Prepend(query));
            await worker.StandardInput.WriteLineAsync(json.AsMemory(), limit.Token);
            worker.StandardInput.Close();
            await worker.WaitForExitAsync(limit.Token);
            await errors;
            if (worker.ExitCode != 0) throw new InvalidDataException();
            var scores = JsonSerializer.Deserialize<double[]>(await output);
            if (scores == null || scores.Length != passages.Length || !scores.All(double.IsFinite)) throw new InvalidDataException();
            return passages.Zip(scores).Where(x => x.Second >= 0.30).OrderByDescending(x => x.Second)
                .Take(10).Select(x => x.First).ToArray();
        }
        finally { if (!worker.HasExited) worker.Kill(true); }
    }
}
