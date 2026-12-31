using System.ComponentModel;
using System.Diagnostics;

if (args is ["completion", "powershell"])
{
    Console.WriteLine("""
        Register-ArgumentCompleter -Native -CommandName lait,lait.exe -ScriptBlock {
            param($wordToComplete, $commandAst, $cursorPosition)
            $elements = $commandAst.CommandElements
            if ($elements.Count -gt 2 -or ($elements.Count -eq 2 -and !$wordToComplete)) { return }
            'help menu demo new add plan build run validate setup devices explain export agents models providers compare guide init analyze diagnose recommend readiness qualify report install update rollback uninstall doctor examples evaluate benchmark test package completion' -split ' ' |
                Where-Object { $_.StartsWith($wordToComplete, [StringComparison]::OrdinalIgnoreCase) }
        }
        """);
    return 0;
}

// Only trust the checkout containing cli/bin/<configuration>/<framework> or the files packed
// beside an installed .NET tool, never the caller's cwd.
var cli = new DirectoryInfo(AppContext.BaseDirectory).Parent?.Parent?.Parent;
var script = cli?.Name == "cli" && cli.Parent is not null ? Path.Combine(cli.Parent.FullName, "lait.ps1")
    : Path.Combine(AppContext.BaseDirectory, "toolkit", "lait.ps1");
if (!File.Exists(script))
{
    Console.Error.WriteLine("lait: expected lait.ps1 in the checkout above cli/bin/<configuration>/<framework>.");
    return 1;
}

var pwsh = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
    "PowerShell", "7", "pwsh.exe");
if (!Path.IsPathFullyQualified(pwsh) || !File.Exists(pwsh))
{
    Console.Error.WriteLine("lait: PowerShell 7 not found under Program Files. Use lait.ps1 directly.");
    return 1;
}

var start = new ProcessStartInfo(pwsh)
{
    UseShellExecute = false,
    ArgumentList = { "-NoProfile", "-File", script }
};
foreach (var token in args) start.ArgumentList.Add(token);

try
{
    using var child = Process.Start(start) ?? throw new InvalidOperationException();
    child.WaitForExit();
    return child.ExitCode;
}
catch (Exception error) when (error is Win32Exception or InvalidOperationException)
{
    Console.Error.WriteLine("lait: could not start or wait for PowerShell 7.");
    return 1;
}
