#requires -Version 7.0
param([switch]$Inspect)
$ErrorActionPreference = 'Stop'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
Push-Location $PSScriptRoot
try {
    dotnet build Checks.csproj -c Release --nologo -warnaserror
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    dotnet bin/Release/net11.0/Checks.dll
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
} finally { Pop-Location }
