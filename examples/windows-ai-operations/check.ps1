#requires -Version 7.0
param([switch]$Inspect, [switch]$CheckIdentity)
$ErrorActionPreference = 'Stop'
if ($Inspect -and $CheckIdentity) { throw 'Choose either compile-only or process identity check.' }
function Unsupported($reason) { "UNSUPPORTED: $reason"; exit 2 }
if (!$IsWindows) { Unsupported 'This runner uses the Windows .NET SDK layout.' }
$root = "$env:ProgramFiles/dotnet"
$compiler = "$root/sdk/11.0.101/Roslyn/bincore/csc.exe"
$pack = Get-ChildItem "$root/packs/Microsoft.NETCore.App.Ref" -Directory -ErrorAction SilentlyContinue |
    Where-Object Name -Match '^11\.0\.\d+$' | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$pack -or !(Test-Path -LiteralPath $compiler)) { Unsupported 'Need SDK 11.0.101 and net11.0 references.' }
$refs = @(Get-ChildItem "$($pack.FullName)/ref/net11.0/*.dll" | ForEach-Object { "-reference:$($_.FullName)" })
$source = @("$PSScriptRoot/Caption.cs", "$PSScriptRoot/TextDraft.cs", "$PSScriptRoot/Recognition.cs")
$temp = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) "caption-$([guid]::NewGuid())")
try {
    $dir = $temp.FullName
    if (!$Inspect) {
        & $compiler -nologo -noconfig -nostdlib -warnaserror -define:SYNTHETIC "-out:$dir/Checks.dll" @refs @source "$PSScriptRoot/Checks.cs"
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
        Set-Content -LiteralPath "$dir/Checks.runtimeconfig.json" -Value '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.0"}}}'
        if ($CheckIdentity) { & "$root/dotnet.exe" "$dir/Checks.dll" identity }
        else { & "$root/dotnet.exe" "$dir/Checks.dll" }
        exit $LASTEXITCODE
    }
    $cache = "$HOME/.nuget/packages"
    $win = 'microsoft.windows.sdk.net.ref/10.0.26100.87/lib/net9.0'
    $ai = 'microsoft.windowsappsdk.ai/2.7.0/lib/net6.0-windows10.0.17763.0'
    foreach ($file in @(
        "$win/Microsoft.Windows.SDK.NET.dll", "$win/WinRT.Runtime.dll",
        "$ai/Microsoft.Graphics.Imaging.Projection.dll", "$ai/Microsoft.Windows.AI.Projection.dll",
        "$ai/Microsoft.Windows.AI.Foundation.Projection.dll", "$ai/Microsoft.Windows.AI.Imaging.Projection.dll",
        "$ai/Microsoft.Windows.AI.ContentSafety.Projection.dll", "$ai/Microsoft.Windows.AI.Text.Projection.dll"
    )) {
        if (!(Test-Path -LiteralPath "$cache/$file")) { Unsupported "Missing cached $file" }
        $refs += "-reference:$cache/$file"
    }
    & $compiler -nologo -noconfig -nostdlib -warnaserror -warnaserror-:1701 -target:library "-out:$dir/Operations.dll" @refs @source
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    "PASS: compile only; SDK 11.0.101, refs $($pack.Name), Windows SDK 10.0.26100.87, App SDK AI 2.7.0."
} finally { Remove-Item -LiteralPath $temp.FullName -Recurse -Force }
