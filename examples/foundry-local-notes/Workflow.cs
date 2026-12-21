interface ILocalModel
{
    bool Staged { get; }
    Task<bool> Registered(CancellationToken ct);
    Task Register(CancellationToken ct);
    Task<bool> Cached(CancellationToken ct);
    Task<bool> Generate(string prompt, Action<string> append, CancellationToken ct);
}

record Result(int Code, string Text);

static class Workflow
{
    public static Task<Result> Run(string[] args, ILocalModel model, CancellationToken ct) =>
        Task.FromResult(new Result(1, "Unavailable"));
}
