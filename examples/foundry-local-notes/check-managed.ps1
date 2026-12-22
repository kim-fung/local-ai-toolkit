# Run in a dedicated pwsh -NoProfile -File process. No package acquisition.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$root = Join-Path $PSScriptRoot '.local-deps'
if (!(Test-Path "$root/feed" -PathType Container)) { throw 'Missing reviewed .local-deps/feed. See docs/foundry-build.md.' }
$env:DOTNET_CLI_HOME = "$root/home"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
$env:DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
$env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
$env:DOTNET_NOLOGO = '1'
$env:NUGET_PACKAGES = "$root/managed-packages"
$env:NUGET_HTTP_CACHE_PATH = "$root/http"
$env:NUGET_PLUGINS_CACHE_PATH = "$root/plugins"
$env:NUGET_SCRATCH = "$root/scratch"
$env:NUGET_CERT_REVOCATION_MODE = 'offline'
$env:TEMP = $env:TMP = "$root/temp"
[void](New-Item -ItemType Directory -Force $env:TEMP)

$options = @('--disable-build-servers', '--artifacts-path', "$root/artifacts", '-p:CheckManagedApi=true')
dotnet restore Notes.csproj @options --locked-mode --force --configfile offline.config -p:NuGetAudit=false
if ($LASTEXITCODE) { exit $LASTEXITCODE }
dotnet build Notes.csproj @options --no-restore --no-incremental -c Release
exit $LASTEXITCODE
