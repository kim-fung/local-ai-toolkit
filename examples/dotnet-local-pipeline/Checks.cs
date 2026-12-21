static class Checks
{
    public static async Task<int> RunAsync()
    {
        Console.WriteLine("TAP version 13");
        int count = 0, failures = 0;

        async Task Check(string name, string expected, Outcome result = Outcome.Complete,
            string[]? chunks = null, Destination first = Destination.Local, Destination backup = Destination.Local,
            string language = "en", bool rollback = false, bool cancelBefore = false, bool cancelDuring = false,
            string[]? backupChunks = null)
        {
            using var caller = new CancellationTokenSource();
            var request = new SummaryRequest("Meet at noon. Bring tea.", "en");
            var opened = new List<string>();
            var output = new List<string>();
            Route Make(string id, Destination destination, string qualified, Outcome status, string[] text) =>
                new(destination, qualified, () =>
                {
                    opened.Add(id);
                    return new Probe(request, caller.Token, status, text, cancelDuring ? caller.Cancel : null);
                });

            var old = Make("old", backup, language, Outcome.Complete, backupChunks ?? ["noon"]);
            var trial = Make("new", first, "en", result, chunks ?? []);
            var pipeline = new Pipeline(old, rollback ? null : trial);
            if (cancelBefore) caller.Cancel();
            string end;
            try { end = (await pipeline.SummarizeAsync(request, output.Add, caller.Token)).ToString(); }
            catch (OperationCanceledException e) when (caller.IsCancellationRequested && e.CancellationToken == caller.Token)
            { end = "cancelled"; }

            var actual = $"{string.Join(',', opened)}|{string.Join(',', output)}|{end}";
            count++;
            if (actual == expected) Console.WriteLine($"ok {count} - {name}");
            else
            {
                failures++;
                Console.WriteLine($"not ok {count} - {name}");
                Console.WriteLine($"# expected {expected}; actual {actual}");
            }
        }

        const Outcome lost = Outcome.UnavailableBeforeEffects;
        await Check("safe local fallback", "new,old|noon|Complete", lost);
        await Check("candidate only", "new|noon|Complete", chunks: ["noon"]);
        await Check("content before trailing space", "new|noon, |Complete", chunks: ["noon", " "]);
        await Check("silent candidate", "new||Incomplete");
        await Check("empty candidate", "new||Incomplete", chunks: [""]);
        await Check("blank candidate", "new| ,\t|Incomplete", chunks: [" ", "\t"]);
        await Check("silent backup", "new,old||Incomplete", lost, backupChunks: []);
        await Check("empty backup", "new,old||Incomplete", lost, backupChunks: [""]);
        await Check("blank backup", "new,old| |Incomplete", lost, backupChunks: [" "]);
        await Check("rollback", "old|noon|Complete", rollback: true);
        await Check("partial stream", "new|no|Incomplete", lost, ["no"]);
        await Check("empty publication prevents retry", "new||Incomplete", lost, [""]);
        await Check("possible tool action", "new||PossibleEffect", Outcome.PossibleEffect);
        await Check("refusal", "new||Denied", Outcome.Denied);
        await Check("cloud primary", "||Denied", first: Destination.Cloud);
        await Check("cloud backup", "new||UnavailableBeforeEffects", lost, backup: Destination.Cloud);
        await Check("unknown backup", "new||UnavailableBeforeEffects", lost, backup: Destination.Unknown);
        await Check("wrong language", "new||UnavailableBeforeEffects", lost, language: "fr");
        await Check("already cancelled", "||cancelled", cancelBefore: true);
        await Check("cancel before retry", "new||cancelled", lost, cancelDuring: true);
        await Check("late chunk after cancellation", "new||cancelled", chunks: ["late"], cancelDuring: true);
        Console.WriteLine($"1..{count}");
        return failures == 0 ? 0 : 1;
    }

    sealed class Probe(SummaryRequest original, CancellationToken caller, Outcome result,
        string[] chunks, Action? interrupt) : IProvider
    {
        public async Task<Outcome> SummarizeAsync(SummaryRequest request, Action<string> emit, CancellationToken token)
        {
            if (!ReferenceEquals(request, original) || token != caller)
                throw new InvalidOperationException("Request or caller token changed");
            await Task.Yield();
            interrupt?.Invoke(); // Deliberately uncooperative: the pipeline must also check.
            foreach (var chunk in chunks) emit(chunk);
            return result;
        }
    }
}
