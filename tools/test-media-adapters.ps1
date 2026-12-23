#Requires -Version 7.0
param([switch]$BuildFixtures)
$ErrorActionPreference = 'Stop'
$source = Join-Path (Split-Path $PSScriptRoot) 'src/MediaAdapters'
$features = 'Classification','Caption','Transcription','Embeddings'
$scratch = Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/media-$([guid]::NewGuid().ToString('N'))"
$settings = @{ DOTNET_CLI_TELEMETRY_OPTOUT='1'; DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE='true'; DOTNET_GENERATE_ASPNET_CERTIFICATE='false' }
$previous = @{}
$null = New-Item -ItemType Directory -Path $scratch
try {
    foreach ($key in $settings.Keys) {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $settings[$key])
    }
    foreach ($name in ($features + 'Together')) {
        $selected = if ($name -eq 'Together') { $features } else { $name }
        $dir = New-Item -ItemType Directory -Path (Join-Path $scratch $name)
        Push-Location $dir.FullName
        try {
            $names = @($selected | ForEach-Object { $_.ToLowerInvariant() })
            foreach ($id in $names) { Copy-Item "$source/local-$id.mjs" . }
            Copy-Item "$source/tests/run.mjs.txt" run.mjs
            node ./run.mjs @names
            if ($LASTEXITCODE) { throw "Node fixture failed: $name" }
            if ($BuildFixtures) {
                foreach ($feature in $selected) { Copy-Item "$source/Local$feature.cs" . }
                Copy-Item "$source/tests/Program.cs.txt" Program.cs
                Copy-Item "$source/../NuGet.Config" .
                @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net11.0</TargetFramework>
    <LangVersion>12</LangVersion>
    <OutputType>Exe</OutputType>
    <UseAppHost>false</UseAppHost>
    <Nullable>enable</Nullable>
    <GenerateDocumentationFile>true</GenerateDocumentationFile>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <DefineConstants>$($selected -join ';')</DefineConstants>
    <NuGetAudit>false</NuGetAudit>
  </PropertyGroup>
</Project>
"@ | Set-Content Fixture.csproj
                dotnet build Fixture.csproj --configfile NuGet.Config --disable-build-servers -v:q
                if ($LASTEXITCODE) { throw "Build failed: $name" }
                dotnet ./bin/Debug/net11.0/Fixture.dll
                if ($LASTEXITCODE) { throw "C# fixture failed: $name" }
            }
            Write-Host "$name passed (Node; .NET fixtures: $BuildFixtures)"
        } finally { Pop-Location }
    }
} finally {
    foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key, $previous[$key]) }
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
