# Child of check-managed.ps1 -Full -LoadNative. Never initialize Foundry or run its host.
param([Parameter(Mandatory)][string]$BuildDirectory)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or !(Split-Path $env:TEMP -Parent).StartsWith("$PSScriptRoot\.local-deps\check-", [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use check-managed.ps1 -Full -LoadNative in a fresh Windows process.'
}
# SHA-256 of win-x64 assets extracted from the reviewed NuGet archives.
$assets = [ordered]@{
    'onnxruntime_providers_shared.dll' = '6CAF57AC07C9CF72FB4E73C5BB0FE156F02DD60BBBD7385530C9A5654F10F950'
    'onnxruntime.dll' = '348C3D29D6995EEE37E3451825EADDB7EA7400BE3AFDA6CA2286B12BC775F042'
    'onnxruntime-genai.dll' = '67086F6DFC760725F15241AE0DFD4955F56FD64FE60BB6E62F453E2C3DE89DBE'
    'Microsoft.Windows.AI.MachineLearning.dll' = '8205A572B36423860A7A584E67D6C4F2DD2ECE497AB8A3C82129C114FB6D7BE0'
    'foundry_local.dll' = '1209B36B956D2211A142256CF6C2277F9C787227475C23917950FD98463783E6'
}
$dir = (New-Item -ItemType Directory -Path "$env:TEMP/probe").FullName
foreach ($name in $assets.Keys) {
    Copy-Item -LiteralPath (Join-Path $BuildDirectory $name) -Destination $dir
    if ((Get-FileHash "$dir/$name" -Algorithm SHA256).Hash -ne $assets[$name]) { throw "Unexpected $name" }
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Loader {
    [DllImport("kernel32.dll", ExactSpelling=true, CharSet=CharSet.Unicode, SetLastError=true)]
    public static extern IntPtr LoadLibraryExW(string file, IntPtr reserved, uint flags);
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern bool FreeLibrary(IntPtr module);
}
'@
foreach ($name in $assets.Keys) {
    # LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32
    $handle = [Loader]::LoadLibraryExW((Join-Path $dir $name), [IntPtr]::Zero, 0x900)
    if ($handle -eq [IntPtr]::Zero) { throw "Load failed: $name (Win32 $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))" }
    if (![Loader]::FreeLibrary($handle)) { throw "Free failed: $name" }
    Write-Output "Loaded and released $name"
}
