#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal)
$ErrorActionPreference = 'Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) { Block 'opt-in required (-RunLocal); no feed or cache inspected' }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { Block 'Windows x64 required' }
. "$PSScriptRoot/../ort-runtime.ps1"

function Assert-File($path, $digest) {
    Assert-LocalRuntimePath $path
    $info = Get-Item -LiteralPath $path -Force
    if ($info.PSIsContainer -or $info.LinkType -or ($info.Attributes -band [IO.FileAttributes]::Offline)) { Block 'local regular file required' }
    if ($digest -and (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne $digest) { Block "digest mismatch: $($info.Name)" }
}

function Invoke-IsolatedDotnet([string[]]$Arguments) {
    $start = [Diagnostics.ProcessStartInfo]::new("$dotnet/dotnet.exe")
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $work
    $start.Environment.Clear()
    $start.Environment['SystemRoot'] = $env:SystemRoot
    $start.Environment['PATH'] = "$env:SystemRoot\System32"
    $start.Environment['DOTNET_CLI_TELEMETRY_OPTOUT'] = '1'
    $start.Environment['DOTNET_EnableDiagnostics'] = '0'
    foreach ($key in 'USERPROFILE','HOME','LOCALAPPDATA','APPDATA','TEMP','TMP','DOTNET_CLI_HOME') { $start.Environment[$key] = $work }
    foreach ($arg in $Arguments) { $start.ArgumentList.Add($arg) }
    $child = [Diagnostics.Process]::Start($start)
    try {
        if (!$child.WaitForExit(120000)) { Block 'child deadline exceeded' }
        if ($child.ExitCode -ne 0) { exit $child.ExitCode }
    } finally {
        if (!$child.HasExited) { $child.Kill($true); $child.WaitForExit() }
        $child.Dispose()
    }
}

$work = Join-Path $PSScriptRoot ".local-deps/run-$([guid]::NewGuid())"
$dotnet = "$env:ProgramFiles/dotnet"
$compiler = "$dotnet/sdk/11.0.101/Roslyn/bincore/csc.dll"
$refs = "$dotnet/packs/Microsoft.NETCore.App.Ref/11.0.1/ref/net11.0"
$feed = "$PSScriptRoot/../foundry-local-notes/.local-deps/feed"
$export = (Import-PowerShellDataFile "$PSScriptRoot/../cached-qwen/pins.psd1").Medium
if ($export.Folder -cne 'qwen3-1.7b-generic-cpu-2/v2') { Block 'unsupported export' }
$source = Join-Path $env:USERPROFILE ".foundry/cache/models/Microsoft/$($export.Folder)"
$export.Files['tokenizer_config.json'] = 'BFD13B57B2E0C2CB582F311C0895F077D16A868C0DC61E4DBBBA544A835341D6'
$files = 'tokenizer_config.json','genai_config.json','tokenizer.json','model.onnx'
$packages = Import-PowerShellDataFile "$PSScriptRoot/runtime.psd1"
$created = $false
try {
    Assert-LocalRuntimePath $work
    Assert-LocalRuntimePath $refs
    Assert-File "$dotnet/dotnet.exe"
    Assert-File $compiler
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work)).AvailableFreeSpace -lt 2GB) { Block 'need 2 GiB staging space' }
    New-Item -ItemType Directory -Path $work | Out-Null
    $created = $true
    foreach ($package in $packages.Keys) {
        $path = "$feed/$package.nupkg"
        Assert-File $path
        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($entry in $packages[$package].Keys) {
                $dest = Join-Path $work (Split-Path $entry -Leaf)
                [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($entry), $dest)
                Assert-File $dest $packages[$package][$entry]
            }
        } finally { $zip.Dispose() }
    }
    $references = @(Get-ChildItem -LiteralPath $refs -Filter '*.dll' | ForEach-Object { "-r:$($_.FullName)" })
    $references += Get-ChildItem -LiteralPath $work -Filter 'Microsoft.*.dll' | ForEach-Object { "-r:$($_.FullName)" }
    Invoke-IsolatedDotnet (@($compiler,'-nologo','-noconfig','-nostdlib','-out:Smoke.dll',"$PSScriptRoot/Program.cs") + $references)
    '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.1"}}}' |
        Set-Content -LiteralPath "$work/Smoke.runtimeconfig.json"
    New-Item -ItemType Directory -Path "$work/model" | Out-Null
    foreach ($name in $files) {
        $digest = $export.Files[$name]
        if ($digest -cnotmatch '^[A-F0-9]{64}$') { Block 'missing digest' }
        Assert-File "$source/$name" $digest
        [IO.File]::Copy("$source/$name", "$work/model/$name", $false)
        Assert-File "$work/model/$name" $digest
    }
    Invoke-IsolatedDotnet @("$work/Smoke.dll", 'smoke')
} catch {
    Block "local prerequisite or staging failure ($($_.Exception.GetType().Name))"
} finally {
    if ($created) { Remove-Item -LiteralPath $work -Recurse -Force }
}
