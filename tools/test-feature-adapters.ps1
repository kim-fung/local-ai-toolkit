#Requires -Version 7.0
param([switch]$BuildFixtures)
$ErrorActionPreference = 'Stop'
$source = Join-Path (Split-Path $PSScriptRoot) 'src/FeatureAdapters'
$features = 'Chat','Summarize','Knowledge','Ocr','Extraction'
$scratch = Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/features-$([guid]::NewGuid().ToString('N'))"
$framework = 'net8.0'
if ($BuildFixtures) {
    # The SDK does not include the .NET 8 build files, and this check stays offline.
    $sdk = [version]((dotnet --version) -replace '-.*')
    $packs = Join-Path (Split-Path (Get-Command dotnet).Source) 'packs/Microsoft.NETCore.App.Ref'
    $cache = if ($env:NUGET_PACKAGES) { $env:NUGET_PACKAGES } else { "$HOME/.nuget/packages" }
    if (!(Test-Path "$packs/8.*") -and !(Test-Path "$cache/microsoft.netcore.app.ref/8.*")) {
        $framework = "net$($sdk.Major).0"
        Write-Host "The .NET 8 build files are not here, so these checks use $framework."
    }
}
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
    <TargetFramework>$framework</TargetFramework>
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
                if ($LASTEXITCODE) { throw "Build failed: $name for $framework" }
                dotnet "$name/bin/Debug/$framework/Fixture.dll"
                if ($LASTEXITCODE) { throw "C# fixture failed: $name" }
            }
            Write-Host "$name passed (Node; .NET fixtures: $BuildFixtures)"
        }
    } finally { Pop-Location }
} finally {
    foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key, $previous[$key]) }
    if (Test-Path $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
