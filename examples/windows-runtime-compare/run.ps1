#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal, [string]$Directory)
$ErrorActionPreference = 'Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
if (!$RunLocal) { Block 'opt-in required (-RunLocal); no cache or model inspected' }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { Block 'Windows x64 required' }
. "$PSScriptRoot/../ort-runtime.ps1"
. "$PSScriptRoot/../pretrained/assets.ps1"

function Check-File($path) {
    Assert-LocalRuntimePath $path
    $file = Get-Item -LiteralPath $path -Force
    if ($file.PSIsContainer -or $file.LinkType -or ($file.Attributes -band [IO.FileAttributes]::Offline)) { Block 'regular local file required' }
}
function Check-Digest($path, $pin) {
    Check-File $path
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -cne $pin) { Block "digest mismatch: $(Split-Path $path -Leaf)" }
}
function Invoke-Worker([string[]]$Arguments) {
    $start = [Diagnostics.ProcessStartInfo]::new("$dotnet/dotnet.exe")
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $work
    $start.Environment.Clear()
    $start.Environment['SystemRoot'] = $env:SystemRoot
    $start.Environment['PATH'] = "$env:SystemRoot\System32"
    $start.Environment['DOTNET_CLI_TELEMETRY_OPTOUT'] = '1'
    $start.Environment['DOTNET_EnableDiagnostics'] = '0'
    foreach ($key in 'HOME','USERPROFILE','TEMP','TMP','APPDATA','LOCALAPPDATA','DOTNET_CLI_HOME') { $start.Environment[$key] = $work }
    foreach ($argument in $Arguments) { $start.ArgumentList.Add($argument) }
    $child = [Diagnostics.Process]::Start($start)
    try {
        if (!$child.WaitForExit(120000)) { Block 'worker timed out' }
        if ($child.ExitCode) { exit $child.ExitCode }
    } finally {
        if (!$child.HasExited) { $child.Kill($true); $child.WaitForExit() }
        $child.Dispose()
    }
}

# Same reviewed DLL digests as ../ort-runtime.ps1. Keep both managed/native pairs separate.
$ml = 'microsoft.windows.ai.machinelearning/2.5.96'
$cache = @{
    "$ml/lib/net8.0-windows10.0.17763.0/Microsoft.ML.OnnxRuntime.dll" = '26B652B471807188DA388D773A9915A1629348F84FB7CB30EEFF84AD27360F54'
    "$ml/runtimes/win-x64/native/onnxruntime.dll" = 'F4904F839C48216FA98C83847A9EB8DED25E3258105630CAD98916329A0538EF'
    'system.numerics.tensors/9.0.0/lib/net8.0/System.Numerics.Tensors.dll' = '0E59EB423D5A7D82998A0537653565D05033B07C606D59ED0756C2FF028343DA'
}
$feed = "$PSScriptRoot/../foundry-local-notes/.local-deps/feed"
$pins = Import-PowerShellDataFile "$PSScriptRoot/../genai-direct/runtime.psd1"
$dotnet = "$env:ProgramFiles/dotnet"
$compiler = "$dotnet/sdk/11.0.101/Roslyn/bincore/csc.dll"
$refs = "$dotnet/packs/Microsoft.NETCore.App.Ref/11.0.1/ref/net11.0"
$created = $false
$stage = 'pretrained MobileNetV2'
try {
    Assert-LocalRuntimePath $env:TEMP
    if (!$Directory) { $Directory = "$env:TEMP/windows-local-ai/models" }
    $model = Select-Assets Vision | Where-Object name -eq 'mobilenetv2-12.onnx'
    $source = Join-Path (Resolve-AssetRoot $Directory) $model.name
    Check-File $source
    Assert-Asset $model $source
    $stage = 'installed SDK 11.0.101 and .NET 11.0.1'
    Check-File "$dotnet/dotnet.exe"
    Check-File $compiler
    Assert-LocalRuntimePath $refs
    Assert-LocalRuntimePath "$dotnet/shared/Microsoft.NETCore.App/11.0.1"
    $references = @(Get-ChildItem -LiteralPath $refs -Filter '*.dll' | ForEach-Object { "-r:$($_.FullName)" })
    $root = "$env:TEMP/windows-local-ai/compare-$([guid]::NewGuid())"
    Assert-LocalRuntimePath $root
    $null = New-Item -ItemType Directory -Path $root
    $created = $true
    $outputs = @{}
    foreach ($version in '1.28.3','1.32.0') {
        $stage = "ORT $version staging"
        $work = "$root/$version"
        $null = New-Item -ItemType Directory -Path $work
        [IO.File]::Copy($source,"$work/$($model.name)")
        Assert-Asset $model "$work/$($model.name)"
        foreach ($key in $cache.Keys) {
            if ($version -eq '1.32.0' -and $key.StartsWith($ml)) { continue }
            $file = "$env:USERPROFILE/.nuget/packages/$key"
            Check-File $file
            $dest = Join-Path $work (Split-Path $key -Leaf)
            [IO.File]::Copy($file,$dest)
            Check-Digest $dest $cache[$key]
        }
        if ($version -eq '1.32.0') {
            'Standalone ORT from local feed (no Foundry activation)'
            foreach ($package in 'microsoft.ml.onnxruntime.1.32.0','microsoft.ml.onnxruntime.managed.1.32.0') {
                $path = "$feed/$package.nupkg"
                Check-File $path
                $zip = [IO.Compression.ZipFile]::OpenRead($path)
                try {
                    foreach ($entry in $pins[$package].Keys) {
                        $dest = Join-Path $work (Split-Path $entry -Leaf)
                        $item = $zip.GetEntry($entry)
                        if (!$item -or $item.Length -gt 128MB) { Block 'missing or oversized DLL' }
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($item,$dest)
                        Check-Digest $dest $pins[$package][$entry]
                    }
                } finally { $zip.Dispose() }
            }
        } else { 'Windows ML 2.5.96 distribution (direct ORT; no catalog activation)' }
        "Staged dependency DLL bytes: $((Get-ChildItem -LiteralPath $work -Filter '*.dll' | Measure-Object Length -Sum).Sum)"
        Invoke-Worker (@($compiler,'-nologo','-nostdlib','-noconfig','-optimize+','-out:Compare.dll','-r:Microsoft.ML.OnnxRuntime.dll',"$PSScriptRoot/Program.cs","$PSScriptRoot/../pretrained/Vision.cs") + $references)
        '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.1"}}}' | Set-Content -LiteralPath "$work/Compare.runtimeconfig.json"
        Invoke-Worker @('Compare.dll','--run-local',$version)
        $outputs[$version] = [float[]]::new(3000)
        $raw = [IO.File]::ReadAllBytes("$work/scores.bin")
        if ($raw.Length -ne 12000) { throw 'incomplete output' }
        [Buffer]::BlockCopy($raw,0,$outputs[$version],0,$raw.Length)
    }
    $a = $outputs['1.28.3']; $b = $outputs['1.32.0']
    $max = 0.0
    foreach ($offset in 0,1000,2000) {
        $left = $right = $offset
        for ($i=$offset; $i -lt $offset+1000; $i++) {
            $max = [Math]::Max($max,[Math]::Abs([double]$a[$i]-$b[$i]))
            if ($a[$i] -gt $a[$left]) { $left = $i }
            if ($b[$i] -gt $b[$right]) { $right = $i }
        }
        if ($left -ne $right) { 'FAIL: top-1 changed'; exit 1 }
    }
    "Compared 3000 logits; max absolute delta=$max; top-1 agreement=3/3"
    if (![double]::IsFinite($max) -or $max -gt 1e-4) { 'FAIL: logit drift'; exit 1 }
    'PASS: matched CPU comparison; catalog and accelerator fallback untested'
} catch {
    Block "$stage ($($_.Exception.GetType().Name)); discard partial results"
} finally {
    if ($created) { Remove-Item -LiteralPath $root -Recurse -Force }
}
