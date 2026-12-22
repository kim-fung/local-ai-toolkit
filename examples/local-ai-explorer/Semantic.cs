using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

static class Semantic
{
    public static async Task<Passage[]> Rank(Passage[] passages, string query, CancellationToken lifetime)
    {
        if (passages.Length > 128) throw new InvalidDataException();
        // The pinned English WordPiece implementation accepts a narrow punctuation set.
        // Normalize only the scoring copy, never the quoted passage or line offsets.
        static string Normalize(string text) => new(text.Select(c => char.IsPunctuation(c) && !".,?!'-".Contains(c) ? ' ' : c).ToArray());
        var json = JsonSerializer.Serialize(passages.Select(p => p.Text).Prepend(query).Select(Normalize));
        var output = await Run("semantic.ps1", json, TimeSpan.FromSeconds(45), lifetime).ConfigureAwait(false);
        lifetime.ThrowIfCancellationRequested();
        var scores = JsonSerializer.Deserialize<double[]>(output);
        if (scores == null || scores.Length != passages.Length || !scores.All(double.IsFinite)) throw new InvalidDataException();
        return passages.Zip(scores).Where(x => x.Second >= 0.30).OrderByDescending(x => x.Second)
            .Take(10).Select(x => x.First).ToArray();
    }

    internal static async Task<string> Run(string script, string json, TimeSpan timeout, CancellationToken lifetime,
        Action<int, int>? probe = null)
    {
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(lifetime);
        limit.CancelAfter(timeout);
        var token = limit.Token;
        // Await job disposal and scratch cleanup before allowing another request.
        return await Task.Run(() => Exchange(script, json, probe, token), token).ConfigureAwait(false);
    }

    static async Task<string> Drain(StreamReader stream, CancellationToken token)
    {
        // 128 scores fit well below this cap. Reject excessive output on either pipe.
        var buffer = new char[16385];
        int used = 0;
        while (used < buffer.Length)
        {
            int read = await stream.ReadAsync(buffer.AsMemory(used), token).ConfigureAwait(false);
            if (read == 0) return new string(buffer, 0, used);
            used += read;
        }
        throw new InvalidDataException("Excessive worker output");
    }

    static async Task<string> Exchange(string script, string json, Action<int, int>? probe, CancellationToken token)
    {
        script = Path.GetFullPath("../../../" + script, AppContext.BaseDirectory);
        var info = new ProcessStartInfo(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "PowerShell/7/pwsh.exe"))
        {
            ArgumentList = { "-NoProfile", "-NonInteractive", "-File", script },
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true
        };
        var work = Path.Combine(Path.GetDirectoryName(script)!, ".local", $"run-{Guid.NewGuid()}");
        info.Environment["EXPLORER_ANSWER_WORK"] = work;
        try { return await Communicate(info, json, probe, token).ConfigureAwait(false); }
        finally
        {
            // A job kill bypasses PowerShell's finally. Allow time for native handles to close.
            if (token.IsCancellationRequested)
                for (int i = 0; i < 10; i++)
                {
                    await Task.Delay(100).ConfigureAwait(false);
                    try { Directory.Delete(work, true); break; }
                    catch (DirectoryNotFoundException) { break; }
                    catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
                }
        }
    }

    static async Task<string> Communicate(ProcessStartInfo info, string json, Action<int, int>? probe, CancellationToken token)
    {
        using var worker = Process.Start(info) ?? throw new IOException();
        using var job = WorkerJob.Attach(worker);
        using var stop = token.Register(job.Dispose);
        token.ThrowIfCancellationRequested();
        var errors = Drain(worker.StandardError, token);
        var output = probe == null ? Drain(worker.StandardOutput, token) : null;
        var stdin = worker.StandardInput.BaseStream;
        await stdin.WriteAsync(Encoding.UTF8.GetBytes("\u0001" + json + "\n"), token).ConfigureAwait(false);
        stdin.Close();
        if (probe != null)
            probe(worker.Id, int.Parse(await worker.StandardOutput.ReadLineAsync(token).ConfigureAwait(false) ?? throw new IOException()));
        output ??= Drain(worker.StandardOutput, token);
        await Task.WhenAll(worker.WaitForExitAsync(token), errors, output).WaitAsync(token).ConfigureAwait(false);
        token.ThrowIfCancellationRequested();
        if (worker.ExitCode != 0) throw new InvalidDataException();
        return await output.ConfigureAwait(false);
    }
}
