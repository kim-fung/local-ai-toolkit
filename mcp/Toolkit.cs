using System.ComponentModel;
using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Lait.Mcp;

sealed record Outcome(string Text, JsonNode? Structured, bool IsError);

/// <summary>Runs fixed lait commands in short-lived PowerShell children and reads the bundled skill guides.</summary>
sealed class Toolkit(string root, string pwsh, TimeSpan timeout)
{
    const int MaxOutput = 200_000;
    const int MaxErrors = 4_000;
    static readonly UTF8Encoding Utf8 = new(false);
    readonly SemaphoreSlim slots = new(4);

    public async Task<Outcome> RunAsync(Tool tool, Values values, CancellationToken cancel)
    {
        if (tool.Command is null) return ReadGuide(values["guide"]);
        await slots.WaitAsync(cancel);
        try { return await InvokeAsync(tool.Command(values), tool.Json, cancel); }
        finally { slots.Release(); }
    }

    async Task<Outcome> InvokeAsync(string[] command, bool json, CancellationToken cancel)
    {
        var start = new ProcessStartInfo(pwsh)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
#if NET11_0_OR_GREATER
            KillOnParentExit = true,
#endif
            WorkingDirectory = root,
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Utf8,
            StandardErrorEncoding = Utf8,
            ArgumentList = { "-NoProfile", "-NonInteractive", "-File", Path.Combine(root, "mcp", "invoke.ps1") }
        };
        foreach (var token in command) start.ArgumentList.Add(token);
        start.Environment["NO_COLOR"] = "1";
        start.Environment["POWERSHELL_TELEMETRY_OPTOUT"] = "1";
        start.Environment["POWERSHELL_UPDATECHECK"] = "Off";

        using var child = Process.Start(start) ?? throw new InvalidOperationException();
#if !NET11_0_OR_GREATER
        using var job = WorkerJob.Attach(child);
#endif
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        limit.CancelAfter(timeout);
        using var stop = limit.Token.Register(() => Kill(child));
        child.StandardInput.Close();
        var errors = ReadAsync(child.StandardError, MaxErrors, true);
        var text = await ReadAsync(child.StandardOutput, MaxOutput, false);
        if (text is null) Kill(child);
        await child.WaitForExitAsync(CancellationToken.None);
        var detail = await errors;

        cancel.ThrowIfCancellationRequested();
        if (limit.IsCancellationRequested) return new($"Stopped after {timeout.TotalSeconds:0} seconds.", null, true);
        if (text is null) return new($"Stopped: output exceeded {MaxOutput} characters.", null, true);
        if (json && Parse(text) is { } structured) return new(text.Trim(), structured, child.ExitCode != 0);
        if (json && child.ExitCode == 0) return new("The toolkit returned an unexpected response.", null, true);
        var plain = Clean(child.ExitCode == 0 ? text : $"{detail}\n{text}");
        return new(plain.Length > 0 ? plain : $"No output (exit code {child.ExitCode}).", null, child.ExitCode != 0);
    }

    // Returns null when the limit is exceeded, unless the rest should be drained and dropped.
    static async Task<string?> ReadAsync(StreamReader reader, int limit, bool drop)
    {
        var text = new StringBuilder();
        var buffer = new char[4096];
        for (int count; (count = await reader.ReadAsync(buffer)) > 0;)
        {
            var room = limit - text.Length;
            if (count > room && !drop) return null;
            text.Append(buffer, 0, Math.Min(count, room));
        }
        return text.ToString();
    }

    static JsonObject? Parse(string text)
    {
        try { return JsonNode.Parse(text) as JsonObject; }
        catch (JsonException) { return null; }
    }

    static string Clean(string text) =>
        string.Concat(text.Where(c => !char.IsControl(c) || c is '\n' or '\t')).Trim();

    static void Kill(Process child)
    {
        try { child.Kill(true); }
        catch (Exception error) when (error is InvalidOperationException or Win32Exception or AggregateException) { } // Already exiting.
    }

    Outcome ReadGuide(string? name)
    {
        // Match against names found on disk, so a request can never form a path.
        var guides = new SortedDictionary<string, string>(StringComparer.Ordinal);
        foreach (var skill in Folders(Path.Combine(root, "plugins", "local-ai-toolkit", "skills")))
        {
            foreach (var file in skill.EnumerateFiles("SKILL.md").Where(IsPlain)) guides[skill.Name] = file.FullName;
            foreach (var folder in Folders(skill.FullName).Where(item => item.Name == "references"))
                foreach (var file in folder.EnumerateFiles("*.md").Where(IsPlain))
                    guides[$"{skill.Name}/{Path.GetFileNameWithoutExtension(file.Name)}"] = file.FullName;
        }
        if (name is null)
        {
            var titles = guides.Select(item => $"{item.Key}: {File.ReadLines(item.Value).FirstOrDefault(line => line.StartsWith("# "))?[2..]}");
            return new("Call read_skill_guide again with one of these names:\n" + string.Join('\n', titles), null, false);
        }
        if (!guides.TryGetValue(name, out var path)) return new("Unknown guide. Omit guide to list the names.", null, true);
        var text = File.ReadAllText(path);
        return text.Length > MaxOutput ? new("This guide is too large to return.", null, true) : new(text, null, false);
    }

    static IEnumerable<DirectoryInfo> Folders(string path) => new DirectoryInfo(path).EnumerateDirectories().Where(IsPlain);

    static bool IsPlain(FileSystemInfo item) => !item.Attributes.HasFlag(FileAttributes.ReparsePoint);
}
