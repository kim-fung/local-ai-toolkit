#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$sdk = dotnet --version
if ($LASTEXITCODE -or $sdk -notmatch '^(\d+)\.\d+\.\d+' -or [int]$Matches[1] -lt 9) { throw 'Requires the .NET SDK 9 or newer.' }
# Build for the installed SDK, so nothing is downloaded. There are no packages.
# dotnet build would leave this framework out of its restore, so use dotnet msbuild.
$log = dotnet msbuild "$PSScriptRoot/Desk.csproj" -restore -p:Configuration=Release -nologo -v:quiet "-p:TargetFramework=net$($Matches[1]).0"
if ($LASTEXITCODE) { [Console]::Error.WriteLine($log -join "`n"); throw 'Build failed.' }
"Built bin/Desk.dll with SDK $sdk."
