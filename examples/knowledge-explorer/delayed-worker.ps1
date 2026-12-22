# Synthetic smoke fixture. Child inherits both output pipes, even after parent exit.
$ErrorActionPreference = 'Stop'
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
$mode = [Console]::ReadLine()
$info = [Diagnostics.ProcessStartInfo]::new("$PSHOME/pwsh.exe")
$info.UseShellExecute = $false
$info.RedirectStandardInput = $true
$info.Arguments = '-NoProfile -NonInteractive -Command "Start-Sleep -Seconds 30"'
$child = [Diagnostics.Process]::Start($info)
[Console]::WriteLine($child.Id)
if ($mode -eq 'hold') { $child.WaitForExit() }
