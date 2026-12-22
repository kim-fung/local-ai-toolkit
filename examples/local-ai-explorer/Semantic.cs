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
        Action<string>? preview = null)
    {
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(lifetime);
        limit.CancelAfter(timeout);
        var token = limit.Token;
        // Await job disposal and scratch cleanup before allowing another request.
        return await Task.Run(() => Exchange(script, json, preview, token), token).ConfigureAwait(false);
    }

    static async Task<string> Drain(StreamReader stream, CancellationToken token, Action<string>? preview = null)
    {
        // 128 scores fit well below this cap. Reject excessive output on either pipe.
        var buffer = new char[16385];
        int used = 0, start = 0, frames = 0;
        string? final = null;
        while (used < buffer.Length)
        {
            int read = await stream.ReadAsync(buffer.AsMemory(used), token).ConfigureAwait(false);
            if (read == 0)
            {
                if (preview == null) return new string(buffer, 0, used);
                if (start != used || final == null || frames==0) throw new InvalidDataException();
                return final;
            }
            // Only chat uses JSON lines: bounded string snapshots, then one result object.
            if (preview != null)
                for (int i=used; i<used+read; i++)
                {
                    if (buffer[i]!='\n') continue;
                    var line = new string(buffer,start,i-start).TrimEnd('\r');
                    start = i+1;
                    if (final != null) throw new InvalidDataException();
                    if (line.StartsWith('{')) { final = line; continue; }
                    var text = JsonSerializer.Deserialize<string>(line);
                    if (++frames>64 || string.IsNullOrEmpty(text) || text.Any(c=>c<' ' || c>'~')) throw new InvalidDataException();
                    token.ThrowIfCancellationRequested();
                    preview(text);
                }
            used += read;
        }
        throw new InvalidDataException("Excessive worker output");
    }

    static async Task<string> Exchange(string script, string json, Action<string>? preview, CancellationToken token)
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
        try { return await Communicate(info, json, preview, token).ConfigureAwait(false); }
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

    static async Task<string> Communicate(ProcessStartInfo info, string json, Action<string>? preview, CancellationToken token)
    {
        using var worker = Process.Start(info) ?? throw new IOException();
        using var job = WorkerJob.Attach(worker);
        using var stop = token.Register(job.Dispose);
        token.ThrowIfCancellationRequested();
        var errors = Drain(worker.StandardError, token);
        var output = Drain(worker.StandardOutput, token, preview);
        var stdin = worker.StandardInput.BaseStream;
        await stdin.WriteAsync(Encoding.UTF8.GetBytes("\u0001" + json + "\n"), token).ConfigureAwait(false);
        stdin.Close();
        await Task.WhenAll(worker.WaitForExitAsync(token), errors, output).WaitAsync(token).ConfigureAwait(false);
        token.ThrowIfCancellationRequested();
        if (worker.ExitCode != 0) throw new InvalidDataException();
        return await output.ConfigureAwait(false);
    }
}
