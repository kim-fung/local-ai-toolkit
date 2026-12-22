#Requires -Version 7.0
param([switch]$BuildFixtures)
$ErrorActionPreference = 'Stop'
$source = Join-Path (Split-Path $PSScriptRoot) 'src/FeatureAdapters'
$features = 'Chat','Summarize','Knowledge','Ocr','Extraction'
$scratch = Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/features-$([guid]::NewGuid().ToString('N'))"
$previous = @{}
$settings = @{ DOTNET_CLI_TELEMETRY_OPTOUT='1'; DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE='true'; DOTNET_GENERATE_ASPNET_CERTIFICATE='false' }
try {
    foreach ($key in $settings.Keys) {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $settings[$key])
    }
    $null = New-Item -ItemType Directory -Path $scratch
    Push-Location $scratch
    try {
        foreach ($name in ($features + 'Together')) {
            $selected = if ($name -eq 'Together') { $features } else { $name }
            $null = New-Item -ItemType Directory -Path "$name/tests" -Force
            Copy-Item "$source/tests/run.mjs" "$name/tests/"
            foreach ($feature in $selected) {
                Copy-Item "$source/local-$($feature.ToLowerInvariant()).mjs" "$name/"
                if ($BuildFixtures) { Copy-Item "$source/Local$feature.cs" "$name/" }
            }
            $names = @($selected | ForEach-Object { $_.ToLowerInvariant() })
            node "$name/tests/run.mjs" @names
            if ($LASTEXITCODE) { throw "Node fixture failed: $name" }
            if ($BuildFixtures) {
                Copy-Item "$source/tests/Program.cs.txt" "$name/Program.cs"
                Copy-Item "$source/../NuGet.Config" "$name/NuGet.Config"
                @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net8.0</TargetFramework>
    <OutputType>Exe</OutputType>
    <UseAppHost>false</UseAppHost>
    <Nullable>enable</Nullable>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <DefineConstants>$($selected -join ';')</DefineConstants>
    <NuGetAudit>false</NuGetAudit>
  </PropertyGroup>
</Project>
"@ | Set-Content "$name/Fixture.csproj"
                dotnet build "$name/Fixture.csproj" --configfile "$name/NuGet.Config" --disable-build-servers -v:q
                if ($LASTEXITCODE) { throw "Build failed: $name (requires local .NET 8 targeting packs)" }
                dotnet "$name/bin/Debug/net8.0/Fixture.dll"
                if ($LASTEXITCODE) { throw "C# fixture failed: $name" }
            }
            Write-Host "$name passed (Node; .NET fixtures: $BuildFixtures)"
        }
    } finally { Pop-Location }
} finally {
    foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key, $previous[$key]) }
    if (Test-Path $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
