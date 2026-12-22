using System.Security.Cryptography;

namespace LocalPipeline;

public sealed record ModelId(string Name, string Revision, string Sha256);
public sealed record Request(string Query, string Language, ModelId Expected);
public enum Location { Unknown, Local, Remote }
public enum Outcome { Incomplete, Complete, Denied, UnavailableBeforeEffects, PossibleEffect, IntegrityFailure }
public sealed record Result(Outcome Status, string Runtime, ModelId Model, bool UsedFallback);

public interface ISession : IDisposable
{
    // Emit serially, only during this call. Finish all work before returning.
    Task<Outcome> StreamAsync(string query, Action<string> emit, CancellationToken token);
}

public sealed record Route(string Runtime, Location Location, string Language, ModelId Model,
    byte[] Artifact, Func<ReadOnlyMemory<byte>, ISession> Open)
{
    internal bool Allows(Request request) => Location == Location.Local &&
        !string.IsNullOrWhiteSpace(Runtime) && !string.IsNullOrWhiteSpace(Language) &&
        Language == request.Language && Model == request.Expected &&
        !string.IsNullOrWhiteSpace(Model.Name) && !string.IsNullOrWhiteSpace(Model.Revision);
}

public static class Pipeline
{
    public static async Task<Result> RunAsync(Request request, Route primary, Action<string> emit,
        TimeSpan timeout, CancellationToken caller = default, Route? fallback = null)
    {
        caller.ThrowIfCancellationRequested();
        if (timeout <= TimeSpan.Zero) throw new ArgumentOutOfRangeException(nameof(timeout));
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(caller);
        limit.CancelAfter(timeout);
        var token = limit.Token;
        try
        {
            if (!primary.Allows(request) || string.IsNullOrWhiteSpace(request.Query))
                return new(Outcome.Denied, primary.Runtime, request.Expected, false);

            var status = await Attempt(primary).ConfigureAwait(false);
            token.ThrowIfCancellationRequested(); // Includes time spent releasing the session.
            if (status != Outcome.UnavailableBeforeEffects || fallback is null || !fallback.Allows(request))
                return new(status, primary.Runtime, request.Expected, false);

            status = await Attempt(fallback).ConfigureAwait(false);
            token.ThrowIfCancellationRequested();
            return new(status, fallback.Runtime, request.Expected, true);
        }
        catch (OperationCanceledException) when (caller.IsCancellationRequested)
        {
            throw new OperationCanceledException(caller);
        }
        catch (OperationCanceledException) when (token.IsCancellationRequested)
        {
            throw new TimeoutException("Local request deadline expired.");
        }

        async Task<Outcome> Attempt(Route route)
        {
            token.ThrowIfCancellationRequested();
            // Open the verified snapshot, not a second read from a mutable source.
            byte[] snapshot = (byte[])route.Artifact.Clone();
            if (Convert.ToHexString(SHA256.HashData(snapshot)) != request.Expected.Sha256)
                return Outcome.IntegrityFailure;
            token.ThrowIfCancellationRequested();
            using var session = route.Open(snapshot);
            token.ThrowIfCancellationRequested();
            bool published = false, content = false;
            var status = await session.StreamAsync(request.Query, chunk =>
            {
                token.ThrowIfCancellationRequested();
                published = true;
                content |= !string.IsNullOrWhiteSpace(chunk);
                emit(chunk);
            }, token).ConfigureAwait(false);
            if (published && status == Outcome.UnavailableBeforeEffects || !content && status == Outcome.Complete)
                return Outcome.Incomplete;
            return status;
        }
    }
}
