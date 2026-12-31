#Requires -Version 7.0
# Run in a fresh pwsh process. No install, publish or registration. Nothing is fetched unless you add -FoundryOnline.
param([switch]$FoundryOnline)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$local = Join-Path $PSScriptRoot '.local'
$env:DOTNET_CLI_HOME = "$local\home"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
$env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
$env:NUGET_PACKAGES = "$local\packages"
$env:NUGET_HTTP_CACHE_PATH = "$local\http"
$env:NUGET_PLUGINS_CACHE_PATH = "$local\plugins"
$env:NUGET_SCRATCH = "$local\scratch"
$env:NUGET_CERT_REVOCATION_MODE = 'offline'
$env:TEMP = $env:TMP = "$local\tmp"
New-Item -ItemType Directory -Force $env:TEMP | Out-Null
$sdk = dotnet --version
if ($sdk -notmatch '^(10|11)\.0\.\d+$') { throw "Expected the x64 .NET 10 or 11 SDK, found $sdk" }
$framework = "net$($Matches[1]).0"
$plan = Import-Csv -LiteralPath ../winui-local-ai/feed.csv
$feed = (Resolve-Path ../winui-local-ai/.local/feed).Path
if (@(Get-ChildItem -Force -LiteralPath $feed).Count -ne $plan.Count) { throw 'Expected only the eight feed.csv archives' }
$files = foreach ($entry in $plan) {
    $file = Get-Item -LiteralPath (Join-Path $feed $entry.archive)
    if ($file.LinkType -or $file.Length -ne [long]$entry.bytes -or
        (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -cne $entry.sha256) {
        throw "Invalid archive: $($entry.archive)"
    }
    $file.FullName
}
dotnet nuget verify @files --all
if ($LASTEXITCODE) { throw 'Signature verification failed' }
dotnet restore --locked-mode --configfile NuGet.Config --disable-build-servers
if ($LASTEXITCODE) { throw 'Locked restore failed' }
$assets = Get-Content -LiteralPath obj/project.assets.json -Raw | ConvertFrom-Json -AsHashtable
if ($assets.project.restore.sources.Count -ne 1 -or !$assets.project.restore.sources.Contains($feed) -or
    $assets.packageFolders.Count -ne 1 -or !$assets.packageFolders.Contains($env:NUGET_PACKAGES)) {
    throw 'Unexpected source or cache'
}
dotnet build -c Release --no-restore --disable-build-servers
if ($LASTEXITCODE) { throw 'Build failed' }

# The Foundry Local worker is optional, because its packages are about 270 MB.
$feed = Join-Path $PSScriptRoot '../foundry-local-notes/.local-deps/feed'
$app = Join-Path $PSScriptRoot 'bin/Release/app'
$worker = Join-Path $app 'foundry'
if (Test-Path -LiteralPath $worker) { Remove-Item -LiteralPath $worker -Recurse -Force }
if (!$FoundryOnline -and !(Test-Path -LiteralPath $feed)) {
    'Built without Foundry Local. To add it, run build.ps1 -FoundryOnline, which gets about 270 MB of packages from nuget.org.'
    return
}
Set-Location -LiteralPath "$PSScriptRoot/Workers/Foundry"
# The lock file pins the content of every package from either source.
dotnet restore --locked-mode --configfile $(if ($FoundryOnline) { 'online.config' } else { 'offline.config' }) --disable-build-servers
if ($LASTEXITCODE) { throw 'Foundry Local restore failed' }
dotnet build -c Release --no-restore --disable-build-servers
if ($LASTEXITCODE) { throw 'Foundry Local worker build failed' }
Copy-Item -LiteralPath "bin/Release/$framework/win-x64" -Destination $worker -Recurse
Get-ChildItem -LiteralPath $worker -Filter '*.lib' | Remove-Item
& "$worker/FoundryWorker.exe" --self-test
if ($LASTEXITCODE) { throw 'Foundry Local worker self-test failed' }
'Built with Foundry Local.'
