using System.Runtime.Versioning;
using Lait.Mcp;

[assembly: SupportedOSPlatform("windows")]

// Stdout carries protocol messages only. Anything written through Console goes to stderr.
Console.SetOut(Console.Error);
if (args.Length > 0) return Fail("no arguments are accepted. See mcp/README.md.");

// Only trust the checkout containing mcp/bin/<configuration>/<framework>, never the caller's cwd.
var mcp = new DirectoryInfo(AppContext.BaseDirectory).Parent?.Parent?.Parent;
if (mcp?.Name != "mcp" || mcp.Parent is not { } checkout ||
    !File.Exists(Path.Combine(checkout.FullName, "lait.ps1")) || !File.Exists(Path.Combine(mcp.FullName, "invoke.ps1")))
    return Fail("expected lait.ps1 in the checkout above mcp/bin/<configuration>/<framework>.");

var pwsh = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
    "PowerShell", "7", "pwsh.exe");
if (!Path.IsPathFullyQualified(pwsh) || !File.Exists(pwsh))
    return Fail("PowerShell 7 not found under Program Files.");

var seconds = 45;
if (Environment.GetEnvironmentVariable("LAIT_MCP_TIMEOUT_SECONDS") is { Length: > 0 } text &&
    (!int.TryParse(text, out seconds) || seconds is < 1 or > 600))
    return Fail("LAIT_MCP_TIMEOUT_SECONDS must be a whole number from 1 to 600.");

var toolkit = new Toolkit(checkout.FullName, pwsh, TimeSpan.FromSeconds(seconds));
await new Server(toolkit, Console.OpenStandardInput(), Console.OpenStandardOutput()).RunAsync();
return 0;

static int Fail(string reason)
{
    Console.Error.WriteLine($"lait-mcp: {reason}");
    return 1;
}
