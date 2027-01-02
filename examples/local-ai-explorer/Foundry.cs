using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

namespace Desk;

// Talks to a separate worker. This process never loads the Foundry Local libraries.
static class Foundry
{
    static string Exe => Path.Combine(AppContext.BaseDirectory,"foundry","FoundryWorker.exe");
    public static bool Installed => File.Exists(Exe);
    public static string DefaultFolder => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".foundry","cache","models");

    public static async Task<FoundryReply> Ask(FoundryRequest request,Action<FoundryReply> progress,TimeSpan timeout,CancellationToken lifetime)
    {
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(lifetime);
        limit.CancelAfter(timeout);
        var token = limit.Token;
        FoundryReply? final = null;
        await Task.Run(()=>WorkerScratch.WithDirectory(async work => {
            Directory.CreateDirectory(work);
            var info = new ProcessStartInfo(Exe) { WorkingDirectory=work };
            info.Environment["EXPLORER_ANSWER_WORK"] = work;
            return await Worker.Communicate(info,JsonSerializer.Serialize(request),token,async output => {
                long total = 0;
                while (await output.ReadLineAsync(token) is { } line)
                {
                    if ((total+=line.Length)>4_000_000) throw new InvalidDataException("Excessive worker output");
                    // A native library can print too. Only replies are JSON objects.
                    if (!line.StartsWith('{')) continue;
                    if (final!=null) throw new InvalidDataException();
                    var reply = JsonSerializer.Deserialize<FoundryReply>(line) ?? throw new InvalidDataException();
                    if (reply.Done) final = reply; else progress(reply);
                }
                return "";
            });
        }),token).ConfigureAwait(false);
        return final ?? throw new InvalidDataException();
    }

    // Whole sentences only. Null when one sentence is too long for a part, because cutting it could lose its meaning.
    public static string[]? Split(string text)
    {
        var parts = new List<string>();
        foreach (var sentence in Regex.Split(text,@"(?<=[.!?])\s+|\s*\n\s*").Select(s=>s.Trim()).Where(s=>s.Length>0))
        {
            if (sentence.Length>FoundryLimits.PartCharacters) return null;
            if (parts.Count>0 && parts[^1].Length+1+sentence.Length<=FoundryLimits.PartCharacters) parts[^1] += " "+sentence;
            else parts.Add(sentence);
        }
        return [.. parts];
    }

    public static bool IsId(string? id) => id is { Length: <=120 } && Regex.IsMatch(id,@"^[A-Za-z0-9._-]+(:\d+)?\z");
}

public sealed partial class Shell
{
    const string FoundryMissing = "This copy of Explorer was built without Foundry Local. See the README to add it.";
    Func<FoundryRequest,Action<FoundryReply>,TimeSpan,CancellationToken,Task<FoundryReply>> askFoundry = Foundry.Ask;
    bool foundryInstalled = Foundry.Installed;

    async Task<FoundryReply> AskFoundry(FoundryRequest request,Action<FoundryReply> progress,TimeSpan timeout,CancellationToken token)
    {
        if (!foundryInstalled) throw new Problem("Failed",FoundryMissing);
        FoundryReply reply;
        try { reply = await askFoundry(request,progress,timeout,token); }
        catch (OperationCanceledException) when (!token.IsCancellationRequested)
        { throw new Problem("Timed out",$"Stopped after {timeout.TotalMinutes:N0} minutes without finishing. Try again, or use shorter text or a smaller model."); }
        catch (Exception ex) when (ex is not (OperationCanceledException or ScratchCleanupException)) { throw FoundryProblem("stopped"); }
        return reply.Error==null ? reply : throw FoundryProblem(reply.Error);
    }

    static Problem FoundryProblem(string code) => new("Failed",code switch {
        "cut-off" => "The model ran out of room before finishing, so its answer was discarded. Try shorter text or another model.",
        "no-answer" => "The model ran out of room before it started its answer. It may have been thinking, which takes up the same room. Try a model that does not think first.",
        "empty" => "The model finished without an answer. Try different text or another model.",
        "too-long" => "That is too long for this model. Shorten the text and try again.",
        "not-saved" => "That model is not fully saved on this PC. Get it again under My models.",
        "unknown" => "Foundry Local does not list that model. It may be too old, or this PC may be offline. Try another model.",
        "changed" => "The size or license no longer matches what you approved. Nothing was downloaded. Look up the models again.",
        "stopped" => "Foundry Local stopped unexpectedly. Close other apps to free memory, or try a smaller model.",
        _ => "Foundry Local could not finish. Check free memory and disk space, then try again."
    },code is "cut-off" or "no-answer" or "empty" or "too-long");
}
