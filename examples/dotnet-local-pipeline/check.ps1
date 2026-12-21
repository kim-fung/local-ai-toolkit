$ErrorActionPreference = 'Stop'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
Push-Location -LiteralPath $PSScriptRoot
try {
    dotnet build Pipeline.csproj -c Release --nologo -warnaserror
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    dotnet bin/Release/net11.0/Pipeline.dll --test
    exit $LASTEXITCODE
} finally { Pop-Location }
