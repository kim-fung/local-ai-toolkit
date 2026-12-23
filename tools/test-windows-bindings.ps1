#requires -Version 7.0
<#
.SYNOPSIS
With -Inspect, compile the four guide fragments against local metadata only.
No restore or execution of the fragments. See docs/maintainers/binding-checks.md.
#>
param([switch]$Inspect)

$ErrorActionPreference = 'Stop'
if (!$Inspect) {
    'NOT CHECKED: pass -Inspect to read local SDK and package references and compile in temp.'
    exit 2
}

function Unsupported($reason) {
    "UNSUPPORTED: $reason"
    exit 2
}

function Get-Fragments($name) {
    $lines = Get-Content -LiteralPath (Join-Path $guides $name) -Encoding utf8
    $blocks = @(for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -cnotmatch '^```csharp\s*$') { continue }
        $start = ++$i
        while ($i -lt $lines.Count -and $lines[$i] -cnotmatch '^```\s*$') { $i++ }
        if ($i -eq $lines.Count -or $i -eq $start) { throw "Invalid fence in $name" }
        $body = $lines[$start..($i - 1)] -join "`n"
        if ([string]::IsNullOrWhiteSpace($body)) { throw "Empty fence in $name" }
        "#line $($start + 1) `"$name`"`n$body`n#line default"
    })
    if ($blocks.Count -ne 2) { throw "Expected two csharp fences in $name; found $($blocks.Count)" }
    $blocks
}

if (!$IsWindows) { Unsupported 'Requires Windows.' }
$dotnet = Join-Path $env:ProgramFiles 'dotnet'
function Find-Version($folder, $pattern) {
    $versions = Get-ChildItem -LiteralPath "$dotnet/$folder" -Directory -ErrorAction SilentlyContinue |
        Where-Object Name -Match $pattern | Sort-Object { [version]$_.Name } -Descending
    if (!$versions) { Unsupported "Missing .NET 11 $folder" }
    ($versions | Select-Object -First 1).Name
}

$sdk = Find-Version 'sdk' '^11\.0\.\d+$'
$pack = Find-Version 'packs/Microsoft.NETCore.App.Ref' '^11\.0\.\d+$'
$compiler = "$dotnet/sdk/$sdk/Roslyn/bincore/csc.exe"
if (!(Test-Path -LiteralPath $compiler -PathType Leaf)) { Unsupported 'Missing SDK compiler.' }
$framework = "$dotnet/packs/Microsoft.NETCore.App.Ref/$pack/ref/net11.0"
if (!(Test-Path -LiteralPath "$framework/System.Runtime.dll")) { Unsupported 'Missing net11.0 references.' }
$references = @(Get-ChildItem -LiteralPath $framework -File -Filter '*.dll' | Sort-Object Name | ForEach-Object FullName)
$cache = "$HOME/.nuget/packages"
$win = 'microsoft.windows.sdk.net.ref/10.0.26100.87/lib/net9.0'
$ml = 'microsoft.windows.ai.machinelearning/2.5.96/lib/net8.0-windows10.0.17763.0'
$ai = 'microsoft.windowsappsdk.ai/2.7.0/lib/net6.0-windows10.0.17763.0'
$packages = @(
    "$win/Microsoft.Windows.SDK.NET.dll"
    "$win/WinRT.Runtime.dll"
    "$ml/Microsoft.ML.OnnxRuntime.dll"
    "$ml/Microsoft.Windows.AI.MachineLearning.Projection.dll"
    "$ai/Microsoft.Graphics.Imaging.Projection.dll"
    "$ai/Microsoft.Windows.AI.Projection.dll"
    "$ai/Microsoft.Windows.AI.Foundation.Projection.dll"
    "$ai/Microsoft.Windows.AI.Imaging.Projection.dll"
)
foreach ($file in $packages) {
    if (!(Test-Path -LiteralPath "$cache/$file" -PathType Leaf)) { Unsupported "Missing cached $file" }
    $references += "$cache/$file"
}

$guides = Join-Path $PSScriptRoot '../plugins/local-ai-toolkit/skills/local-ai-toolkit/references'
$score, $qualify = Get-Fragments 'windows-ml.md'
$startup = Select-String -LiteralPath "$guides/windows-ml.md" -Pattern '`(await Microsoft\.Windows\.AI\.MachineLearning\.ExecutionProviderCatalog\.GetDefault\(\)\.RegisterCertifiedAsync\(\);)`' -CaseSensitive -AllMatches
if (@($startup.Matches).Count -ne 1) { throw 'Expected one Windows ML registration precondition' }
$registration = $startup.Matches[0].Groups[1].Value
$classic, $modern = Get-Fragments 'windows-ai-apis.md'
$source = @"
using System;
using System.Threading.Tasks;
namespace ML {
    using System.Collections.Generic;
    using System.Linq;
    using Microsoft.ML.OnnxRuntime;
    static class Check {
$score
        static async Task Initialize() {
#line $($startup.LineNumber) "windows-ml.md"
$registration
#line default
        }
        static float[] Qualify(string epName, string modelPath, float[] pixels, string[] labels) {
$qualify
        }
    }
}
namespace Classic {
    using System.Linq;
    using System.Threading;
    using Windows.Media.Ocr;
    static class Check {
        static async Task<string> Read(Windows.Graphics.Imaging.SoftwareBitmap bitmap, Windows.Globalization.Language language, CancellationToken token) {
$classic
        }
    }
}
namespace Modern {
    using System.Text;
    using System.Threading;
    using Microsoft.Windows.AI;
    using Microsoft.Windows.AI.Imaging;
    using Microsoft.Graphics.Imaging;
    static class Check {
        static async Task<string> Read(Windows.Graphics.Imaging.SoftwareBitmap bitmap, CancellationToken token) {
$modern
        }
    }
}
"@

$temp = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) "bindings-$([guid]::NewGuid())")
try {
    $inputFile = Join-Path $temp.FullName 'Bindings.cs'
    Set-Content -LiteralPath $inputFile -Value $source -Encoding utf8
    $refs = $references | ForEach-Object { "-reference:$_" }
    "SDK $sdk; .NET refs $pack; Windows SDK refs 10.0.26100.87; Windows ML 2.5.96; App SDK AI 2.7.0"
    & $compiler -nologo -noconfig -nostdlib -target:library "-out:$($temp.FullName)/Bindings.dll" @refs $inputFile
    if ($LASTEXITCODE -ne 0) { throw "Binding compilation failed (csc exit $LASTEXITCODE)." }
} finally {
    Remove-Item -LiteralPath $temp.FullName -Recurse -Force
}
'PASS: four C# fragments and inline registration compiled only; no runtime checks.'
