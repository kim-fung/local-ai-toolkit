param([switch]$RunLocal, [string]$Batch, [string]$Classify, [switch]$Train)
$ErrorActionPreference = 'Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) { Block 'opt-in required (-RunLocal)' }
if ($Train -and ($PSBoundParameters.ContainsKey('Batch') -or $PSBoundParameters.ContainsKey('Classify'))) {
    Write-Output 'FAIL: use -Train alone with -RunLocal'
    exit 1
}
if ($PSBoundParameters.ContainsKey('Batch') -and $PSBoundParameters.ContainsKey('Classify')) {
    Write-Output 'FAIL: choose either -Batch or -Classify'
    exit 1
}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    Block 'requires Windows x64 PowerShell 7'
}

$package = "$env:USERPROFILE/.nuget/packages"
$ml = 'microsoft.windows.ai.machinelearning/2.5.96'
$files = @{
    "$ml/lib/net8.0-windows10.0.17763.0/Microsoft.ML.OnnxRuntime.dll" = '26B652B471807188DA388D773A9915A1629348F84FB7CB30EEFF84AD27360F54'
    "$ml/runtimes/win-x64/native/onnxruntime.dll" = 'F4904F839C48216FA98C83847A9EB8DED25E3258105630CAD98916329A0538EF'
    'system.numerics.tensors/9.0.0/lib/net8.0/System.Numerics.Tensors.dll' = '0E59EB423D5A7D82998A0537653565D05033B07C606D59ED0756C2FF028343DA'
}
$root = "$env:ProgramFiles/dotnet"
$hostExe = "$root/dotnet.exe"
$compiler = "$root/sdk/11.0.101/Roslyn/bincore/csc.dll"
$refs = "$root/packs/Microsoft.NETCore.App.Ref/11.0.1/ref/net11.0"
foreach ($file in $files.Keys) {
    if (!(Test-Path -LiteralPath "$package/$file" -PathType Leaf)) { Block 'runtime DLL missing' }
}

$temp = Join-Path $env:TEMP "winml-$([guid]::NewGuid())"
$null = New-Item -ItemType Directory -Path $temp
$prior = $env:DOTNET_CLI_TELEMETRY_OPTOUT
try {
    $env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    foreach ($file in $files.Keys) {
        $copy = Join-Path $temp (Split-Path $file -Leaf)
        Copy-Item -LiteralPath "$package/$file" -Destination $copy
        if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne $files[$file]) {
            Block 'runtime DLL hash mismatch'
        }
    }
    foreach ($item in $hostExe, $compiler, $refs, "$root/shared/Microsoft.NETCore.App/11.0.1") {
        if (!(Test-Path -LiteralPath $item)) { Block 'requires SDK 11.0.101 and .NET 11.0.1' }
    }
    # Call Roslyn directly: no restore, project evaluation or package sources.
    $references = Get-ChildItem -LiteralPath $refs -Filter '*.dll' | ForEach-Object { "-r:$($_.FullName)" }
    $diagnostics = & $hostExe $compiler -nologo -noconfig -nostdlib @references "-r:$temp/Microsoft.ML.OnnxRuntime.dll" "-out:$temp/Smoke.dll" "$PSScriptRoot/Smoke.cs" "$PSScriptRoot/Trained.cs"
    foreach ($line in $diagnostics) { [Console]::Error.WriteLine($line) }
    if ($LASTEXITCODE) { exit 1 }
    '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.1"}}}' |
        Set-Content -LiteralPath "$temp/Smoke.runtimeconfig.json"
    $appArgs = @('--run-local')
    if ($Train) { $appArgs += '--train' }
    if ($PSBoundParameters.ContainsKey('Batch')) { $appArgs += "--batch=$Batch" }
    if ($PSBoundParameters.ContainsKey('Classify')) { $appArgs += "--classify=$Classify" }
    & $hostExe "$temp/Smoke.dll" @appArgs
    exit $LASTEXITCODE
} finally {
    $env:DOTNET_CLI_TELEMETRY_OPTOUT = $prior
    Remove-Item -LiteralPath $temp -Recurse -Force
}
