#nullable enable
using System;
using System.Threading;
using System.Threading.Tasks;

namespace WinAi.Integration;

/// <summary>Single-turn chat; the host owns history and review.</summary>
public static class LocalChat
{
    /// <summary>Return a manual reply or ask one approved local provider (prompt, cancellation). Supply exactly one.</summary>
    public static async Task<string> ReplyAsync(string prompt, string? manual = null,
        Func<string, CancellationToken, Task<string>>? provider = null, CancellationToken cancellation = default)
    {
        cancellation.ThrowIfCancellationRequested();
        ArgumentException.ThrowIfNullOrWhiteSpace(prompt);
        if ((manual is null) == (provider is null)) throw new ArgumentException("Supply either manual text or a provider.");
        if (provider is null)
        {
            ArgumentException.ThrowIfNullOrWhiteSpace(manual);
            return manual;
        }
        string reply = await provider(prompt, cancellation).ConfigureAwait(false);
        cancellation.ThrowIfCancellationRequested();
        if (string.IsNullOrWhiteSpace(reply)) throw new InvalidOperationException("Expected a nonblank reply.");
        return reply;
    }
}
