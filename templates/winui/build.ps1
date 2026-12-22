#Requires -Version 7.0
param([string]$Feed)
# Run in a fresh pwsh process. No fetch, install, publish or registration.
$ErrorActionPreference = 'Stop'
if ($Feed -notmatch '^[a-z]:[\\/]' -or $Feed -match '[;%$]' -or ![IO.Path]::IsPathFullyQualified($Feed)) { throw 'Supply -Feed with an absolute local drive path.' }
$source = [IO.DirectoryInfo]::new($Feed)
if ([IO.DriveInfo]::new($source.Root.Name).DriveType -ne 'Fixed') { throw 'Expected fixed local storage' }
for ($dir = $source; $dir; $dir = $dir.Parent) {
    if (!$dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Missing or linked feed directory' }
}
Set-Location -LiteralPath $PSScriptRoot
if ((Get-Content capability.txt -Raw).TrimEnd("`r","`n") -cnotin 'knowledge','search','chat','vision','ocr') { throw 'Unknown capability' }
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
if ((dotnet --version) -ne '11.0.101') { throw 'Expected x64 SDK 11.0.101' }
$plan = Import-Csv -LiteralPath feed.csv
$feed = $source.FullName.TrimEnd('\')
if (@(Get-ChildItem -Force -LiteralPath $feed).Count -ne $plan.Count) { throw 'Expected only the eight feed.csv archives' }
$files = foreach ($entry in $plan) {
    $file = Get-Item -LiteralPath (Join-Path $feed $entry.archive)
    if ($file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $file.Length -ne [long]$entry.bytes -or
        (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -cne $entry.sha256) {
        throw "Invalid archive: $($entry.archive)"
    }
    $file.FullName
}
dotnet nuget verify @files --all
if ($LASTEXITCODE) { throw 'Signature verification failed' }
dotnet restore --source $feed --locked-mode --configfile NuGet.Config --disable-build-servers
if ($LASTEXITCODE) { throw 'Locked restore failed' }
$assets = Get-Content -LiteralPath obj/project.assets.json -Raw | ConvertFrom-Json -AsHashtable
if ($assets.project.restore.sources.Count -ne 1 -or !$assets.project.restore.sources.Contains($feed) -or
    $assets.packageFolders.Count -ne 1 -or !$assets.packageFolders.Contains($env:NUGET_PACKAGES)) {
    throw 'Unexpected source or cache'
}
dotnet build -c Release --no-restore --disable-build-servers
if ($LASTEXITCODE) { throw 'Build failed' }
