# Run in a dedicated pwsh -NoProfile -File process. No package acquisition.
param([switch]$Full, [switch]$LoadNative)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$root = Join-Path $PSScriptRoot '.local-deps'
if (!(Test-Path "$root/feed" -PathType Container)) { throw 'Missing reviewed .local-deps/feed. See docs/foundry-build.md.' }
if ($LoadNative -and (!$Full -or !$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64')) {
    throw 'Native load requires -Full and Windows x64 PowerShell.'
}
$root = Join-Path $root "check-$([guid]::NewGuid())"
$env:DOTNET_CLI_HOME = "$root/home"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
$env:DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
$env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
$env:DOTNET_NOLOGO = '1'
$env:NUGET_PACKAGES = "$root/packages"
$env:NUGET_HTTP_CACHE_PATH = "$root/http"
$env:NUGET_PLUGINS_CACHE_PATH = "$root/plugins"
$env:NUGET_SCRATCH = "$root/scratch"
$env:NUGET_CERT_REVOCATION_MODE = 'offline'
$env:TEMP = $env:TMP = "$root/temp"
[void](New-Item -ItemType Directory -Force $env:TEMP)

$options = @('--disable-build-servers', '--artifacts-path', "$root/artifacts", "-p:CheckManagedApi=$(!$Full)")
try {
    dotnet restore Notes.csproj @options --locked-mode --force --configfile offline.config -p:NuGetAudit=false
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    dotnet build Notes.csproj @options --no-restore --no-incremental -c Release
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    if ($LoadNative) {
        $dll = @(Get-ChildItem "$root/artifacts/bin" -Recurse -File -Filter foundry_local.dll)
        if ($dll.Count -ne 1) { throw 'Expected one Foundry native build output.' }
        & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File ./probe-native.ps1 $dll[0].DirectoryName
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
    }
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
