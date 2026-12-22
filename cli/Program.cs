using System.ComponentModel;
using System.Diagnostics;

if (args is ["completion", "powershell"])
{
    Console.WriteLine("""
        Register-ArgumentCompleter -Native -CommandName winai,winai.exe -ScriptBlock {
            param($wordToComplete, $commandAst, $cursorPosition)
            $elements = $commandAst.CommandElements
            if ($elements.Count -gt 2 -or ($elements.Count -eq 2 -and !$wordToComplete)) { return }
            'help menu demo new add plan build run validate setup devices explain export agents models providers compare guide init analyze diagnose recommend readiness qualify report install update rollback uninstall doctor examples evaluate benchmark test package completion' -split ' ' |
                Where-Object { $_.StartsWith($wordToComplete, [StringComparison]::OrdinalIgnoreCase) }
        }
        """);
    return 0;
}

// Only trust the checkout containing cli/bin/<configuration>/net11.0, never the caller's cwd.
var cli = new DirectoryInfo(AppContext.BaseDirectory).Parent?.Parent?.Parent;
if (cli?.Name != "cli" || cli.Parent is null || !File.Exists(Path.Combine(cli.Parent.FullName, "winai.ps1")))
{
    Console.Error.WriteLine("winai: expected winai.ps1 in the checkout above cli/bin/<configuration>/net11.0.");
    return 1;
}

var pwsh = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
    "PowerShell", "7", "pwsh.exe");
if (!Path.IsPathFullyQualified(pwsh) || !File.Exists(pwsh))
{
    Console.Error.WriteLine("winai: PowerShell 7 not found under Program Files. Use winai.ps1 directly.");
    return 1;
}

var start = new ProcessStartInfo(pwsh)
{
    UseShellExecute = false,
    ArgumentList = { "-NoProfile", "-File", Path.Combine(cli.Parent.FullName, "winai.ps1") }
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
    Console.Error.WriteLine("winai: could not start or wait for PowerShell 7.");
    return 1;
}
