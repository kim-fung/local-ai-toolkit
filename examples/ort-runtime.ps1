#Requires -Version 7.0
# Shared only by the opt-in Windows ML examples. No acquisition or package restore.
function Assert-LocalRuntimePath([string]$Path) {
    if ($Path -notmatch '^[a-z]:[\\/]' -or [IO.DriveInfo]::new($Path.Substring(0,3)).DriveType -ne 'Fixed') {Block 'fixed local runtime storage required'}
    # Walk from the drive down, before resolving a descendant below a junction.
    $full=[IO.Path]::GetFullPath($Path)
    $at=[IO.Path]::GetPathRoot($full)
    foreach ($part in $full.Substring($at.Length).Split('\',[StringSplitOptions]::RemoveEmptyEntries)) {
        $at=[IO.Path]::Combine($at,$part)
        try {$attributes=[IO.File]::GetAttributes($at)}
        catch [IO.FileNotFoundException],[IO.DirectoryNotFoundException] { break }
        if ($attributes -band [IO.FileAttributes]::ReparsePoint) {Block 'linked runtime storage'}
    }
}

function Invoke-CachedRuntime {
    param([string[]]$Sources,[string[]]$AppArgs,[string]$Work)
    $ErrorActionPreference='Stop'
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
    foreach ($location in $Work,$hostExe,$compiler,$refs,"$root/shared/Microsoft.NETCore.App/11.0.1") {
        Assert-LocalRuntimePath $location
    }
    foreach ($file in $files.Keys) {
        Assert-LocalRuntimePath "$package/$file"
        if (!(Test-Path -LiteralPath "$package/$file" -PathType Leaf)) { Block 'runtime DLL missing' }
    }
    foreach ($file in $files.Keys) {
        $copy = Join-Path $Work (Split-Path $file -Leaf)
        [IO.File]::Copy("$package/$file",$copy,$false)
        if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -cne $files[$file]) {
            Block 'runtime DLL hash mismatch'
        }
    }
    foreach ($item in $hostExe, $compiler, $refs, "$root/shared/Microsoft.NETCore.App/11.0.1") {
        if (!(Test-Path -LiteralPath $item)) { Block 'requires SDK 11.0.101 and .NET 11.0.1' }
    }
    $prior = $env:DOTNET_CLI_TELEMETRY_OPTOUT
    try {
        $env:DOTNET_CLI_TELEMETRY_OPTOUT='1'
        $references = Get-ChildItem -LiteralPath $refs -Filter '*.dll' | ForEach-Object { "-r:$($_.FullName)" }
        $diagnostics = & $hostExe $compiler -nologo -noconfig -nostdlib @references "-r:$Work/Microsoft.ML.OnnxRuntime.dll" "-out:$Work/Local.dll" @Sources
        foreach ($line in $diagnostics) { [Console]::Error.WriteLine($line.Replace($Work,'<temporary>')) }
        if ($LASTEXITCODE) { exit 1 }
        '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.1"}}}' |
            Set-Content -LiteralPath "$Work/Local.runtimeconfig.json"
        & $hostExe "$Work/Local.dll" @AppArgs
        exit $LASTEXITCODE
    } finally { $env:DOTNET_CLI_TELEMETRY_OPTOUT = $prior }
}
