// One JSON line in, JSON lines out. Compiled into both the window and the worker.
sealed record FoundryRequest(string Action, string Cache)
{
    public string Model { get; init; } = "";
    public string Text { get; init; } = "";
    // Summaries only, instead of Text. Each part gets its own summary.
    public string[] Parts { get; init; } = [];
    // Alternating earlier messages and answers, oldest first.
    public string[] History { get; init; } = [];
    // What the person saw when confirming a download. The worker refuses anything else.
    public int ApprovedMb { get; init; }
    public string ApprovedLicense { get; init; } = "";
}

sealed record FoundryReply
{
    public bool Done { get; init; }
    public string? Error { get; init; }
    public string? Draft { get; init; }
    public double? Percent { get; init; }
    public string? Text { get; init; }
    public CatalogEntry[]? Models { get; init; }
}

sealed record CatalogEntry(string Id, string Task, string License, string LicenseText, int SizeMb, bool Cached, string Device);

static class FoundryLimits
{
    public const int Characters = 8000;
    // Small models drop words such as "not" more easily in longer text.
    public const int PartCharacters = 600;
}

static class Prompts
{
    // The same as in the apps the toolkit makes, so both give the same result. The text follows it.
    public const string Summary = "Shorten this text. Keep every decision, task, name, date, number, condition and \"not\". " +
        "If the text says something is unknown, undecided or not done, say so. Leave out small talk. Add nothing. " +
        "Reply with short sentences only.\nText: ";
    public const string BeforeText = "\nText: ";
    public static string Shorten => Summary[..^BeforeText.Length];
}
