#requires -Version 7.0
param([switch]$Inspect)
$ErrorActionPreference = 'Stop'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
Push-Location -LiteralPath $PSScriptRoot
try {
    dotnet build Checks.csproj -c Release --nologo -warnaserror
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    dotnet bin/Release/net11.0/Checks.dll
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
} finally { Pop-Location }

$source = @("$PSScriptRoot/ScanSession.cs", "$PSScriptRoot/WindowsOcr.cs")
if (Select-String -LiteralPath $source -Pattern '\bPackage\.Current\b' -Quiet) {
    throw 'Identity must be checked without Package.Current.'
}
if (Select-String -LiteralPath $source -Pattern 'Clipboard|SetClipboardData' -Quiet) {
    throw 'Keep clipboard handling in the application, outside recognition.'
}
'PASS: no clipboard API names in service sources (static check).'
if (!$Inspect) { 'Windows binding not compiled; use -Inspect for a metadata-only check.'; exit 0 }

function Unsupported($reason) { "UNSUPPORTED: $reason"; exit 2 }
if (!$IsWindows) { Unsupported 'Windows required for this check.' }
$root = Join-Path $env:ProgramFiles 'dotnet'
$compiler = "$root/sdk/11.0.101/Roslyn/bincore/csc.exe"
$pack = Get-ChildItem "$root/packs/Microsoft.NETCore.App.Ref" -Directory -ErrorAction SilentlyContinue |
    Where-Object Name -Match '^11\.0\.\d+$' | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$pack -or !(Test-Path -LiteralPath $compiler)) { Unsupported 'Need SDK 11.0.101 and net11.0 reference pack.' }
$cache = "$HOME/.nuget/packages/microsoft.windows.sdk.net.ref/10.0.26100.87/lib/net9.0"
$refs = @(Get-ChildItem "$($pack.FullName)/ref/net11.0/*.dll" | ForEach-Object { "-reference:$($_.FullName)" })
foreach ($name in 'Microsoft.Windows.SDK.NET.dll','WinRT.Runtime.dll') {
    if (!(Test-Path -LiteralPath "$cache/$name")) { Unsupported "Missing cached Windows SDK 10.0.26100.87 $name" }
    $refs += "-reference:$cache/$name"
}
$out = "$PSScriptRoot/obj/Release/WindowsOcr.dll"
# Keep version unification warnings visible: these cached projections target older framework assemblies.
& $compiler -nologo -noconfig -nostdlib -nullable:enable -warnaserror -warnaserror-:1701 -target:library "-out:$out" @refs @source
if ($LASTEXITCODE) { exit $LASTEXITCODE }
"PASS: compiled only, SDK 11.0.101, refs $($pack.Name), Windows SDK 10.0.26100.87. No OCR executed."
