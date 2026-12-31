param([switch]$WithNode)
$ErrorActionPreference = 'Stop'
$settings = @{
    DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
    DOTNET_CLI_HOME = "$PSScriptRoot/.local"
    DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
    DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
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
    $expected.Reader = @(
        'meeting: The meeting date is not approved.'
        'No result'
        'parking: Charging is available in the garage.'
        'parking: Charging is available in the garage.'
        'No result'
        'No result'
        'No result'
        'Cancelled'
        'Provider failed'
        'Invalid input'
    ) -join "`n"
    $expected.CaptionDesk = "Stale preview suppressed`nManual: Red sign`nPreview cleared"
    foreach ($name in 'LocalPipeline','Rank','Verify','Reader','CaptionDesk','Checks') {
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
    if ($WithNode) {
        $lines = node Reader/reader.mjs
        if ($LASTEXITCODE -or ($lines -join "`n") -cne $expected.Reader) { throw 'JavaScript reader output mismatch' }
        'PASS: .NET and JavaScript matched all ten expected reader outcomes.'
        node --test javascript/search.test.mjs
        if ($LASTEXITCODE) { throw 'JavaScript search checks failed' }
        node --test javascript/captions.test.mjs
        if ($LASTEXITCODE) { throw 'JavaScript caption checks failed' }
        node ../examples/electron-image-service/review.mjs
        if ($LASTEXITCODE) { throw 'Caption review example failed' }
    }
} finally {
    foreach ($key in $prior.Keys) { [Environment]::SetEnvironmentVariable($key, $prior[$key]) }
    Pop-Location
}
