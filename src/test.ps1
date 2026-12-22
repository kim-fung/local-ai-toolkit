$ErrorActionPreference = 'Stop'
$settings = @{
    DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
    DOTNET_CLI_HOME = "$PSScriptRoot/.local"
    DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
    NUGET_PACKAGES = "$PSScriptRoot/.local/packages"
}
$prior = @{}
Push-Location -LiteralPath $PSScriptRoot
try {
    foreach ($key in $settings.Keys) {
        $prior[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $settings[$key])
    }
    if ((dotnet --version | Select-Object -Last 1) -notmatch '^11\.') { throw 'Select a local .NET 11 SDK.' }
    $expected = @{ Rank = 'managed-lexical: A,C,B'; Verify = "Abstain`nA: Not allowed" }
    foreach ($name in 'LocalPipeline','Rank','Verify','Checks') {
        dotnet build "$name/$name.csproj" -c Release --nologo -warnaserror --disable-build-servers
        if ($LASTEXITCODE) { throw "$name build failed" }
        if ($name -eq 'LocalPipeline') { continue }
        $lines = dotnet "$name/bin/Release/net11.0/$name.dll"
        if ($LASTEXITCODE) { throw "$name failed" }
        $lines
        if ($expected.ContainsKey($name) -and ($lines -join "`n") -cne $expected[$name]) {
            throw "$name output mismatch"
        }
    }
} finally {
    foreach ($key in $prior.Keys) { [Environment]::SetEnvironmentVariable($key, $prior[$key]) }
    Pop-Location
}
