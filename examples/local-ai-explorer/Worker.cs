using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

// Runs a separate program, gives it one line of JSON and reads its answer. Cancelling ends it.
static class Worker
{
    internal static async Task<string> Drain(StreamReader stream, CancellationToken token)
    {
        // What these programs write fits well below this cap.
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

    internal static async Task<string> Communicate(ProcessStartInfo info, string json, CancellationToken token, Func<StreamReader, Task<string>> read)
    {
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        info.RedirectStandardInput = info.RedirectStandardOutput = info.RedirectStandardError = true;
        info.StandardOutputEncoding = Encoding.UTF8;
        using var worker = Process.Start(info) ?? throw new IOException();
        using var job = WorkerJob.Attach(worker);
        using var stop = token.Register(job.Dispose);
        token.ThrowIfCancellationRequested();
        var errors = Drain(worker.StandardError, token);
        var output = read(worker.StandardOutput);
        var stdin = worker.StandardInput.BaseStream;
        await stdin.WriteAsync(Encoding.UTF8.GetBytes("\u0001" + json + "\n"), token).ConfigureAwait(false);
        stdin.Close();
        await Task.WhenAll(worker.WaitForExitAsync(token), errors, output).WaitAsync(token).ConfigureAwait(false);
        token.ThrowIfCancellationRequested();
        if (worker.ExitCode != 0) throw new InvalidDataException();
        return await output.ConfigureAwait(false);
    }
}
