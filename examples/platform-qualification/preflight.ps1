#requires -Version 7.4
[CmdletBinding(PositionalBinding=$false)]
param([switch]$Inspect)
$ErrorActionPreference = 'Stop'
if (!$Inspect) { 'BLOCKED: -Inspect opt-in required; no inventory read'; exit 2 }
if (!$IsWindows) { 'BLOCKED: Windows required'; exit 2 }
. "$PSScriptRoot/score.ps1"

# Check only named files. Never resolve an executable through PATH or follow a link.
function Test-Artifact([string]$Path, [string[]]$Pin) {
    try {
        if ($Path -notmatch '^[a-z]:[\\/]' -or $Path.Substring(2).Contains(':')) { return $false }
        $full = [IO.Path]::GetFullPath($Path)
        $at = [IO.Path]::GetPathRoot($full)
        if ([IO.DriveInfo]::new($at).DriveType -ne 'Fixed') { return $false }
        foreach ($part in $full.Substring($at.Length).Split('\')) {
            $at = [IO.Path]::Combine($at,$part)
            $flags = [IO.File]::GetAttributes($at)
            # Reparse point, offline, recall on open or recall on data access.
            if ([int]$flags -band 0x441400) { return $false }
        }
        if ($flags -band [IO.FileAttributes]::Directory -or [IO.FileInfo]::new($full).Length -le 0) { return $false }
        if (!$Pin) { return $true }
        return $Pin -ccontains (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash
    } catch { return $false }
}

$examples = "$PSScriptRoot/.."
$cache = "$HOME/.nuget/packages"
$ml = "$cache/microsoft.windows.ai.machinelearning/2.5.96"
$ai = "$cache/microsoft.windowsappsdk.ai/2.7.0/lib/net6.0-windows10.0.17763.0"
$sdk = "$cache/microsoft.windows.sdk.net.ref/10.0.26100.87/lib/net9.0"
$feed = "$examples/foundry-local-notes/.local-deps/feed"
$programs = "$env:LOCALAPPDATA/Programs"
$os = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
$processArch = [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
$adapter = Test-Artifact "$examples/chat-console/chat.mjs"
$facts = @{
    'windows-ml' = @{
        'managed-pin' = Test-Artifact "$ml/lib/net8.0-windows10.0.17763.0/Microsoft.ML.OnnxRuntime.dll" '26B652B471807188DA388D773A9915A1629348F84FB7CB30EEFF84AD27360F54'
        'native-x64-pin' = Test-Artifact "$ml/runtimes/win-x64/native/onnxruntime.dll" 'F4904F839C48216FA98C83847A9EB8DED25E3258105630CAD98916329A0538EF'
    }
    foundry = @{
        'sdk-archive' = Test-Artifact "$feed/microsoft.ai.foundry.local.2.5.0.nupkg"
        # The checkout enforces CRLF; qualify-offline hashes canonical LF.
        'lock-pin' = Test-Artifact "$examples/foundry-local-notes/packages.lock.json" @(
            '443A5736EB23F3A984F87CDCCD39CAD520D5422C72416C28ED2B7F2ABCB77E34'
            '27E809309290CEC9883DEE1E048734BC46C7F83E8A2628D629B1C21497BCF731'
        )
    }
    'windows-ai' = @{
        'imaging-projection' = Test-Artifact "$ai/Microsoft.Windows.AI.Imaging.Projection.dll"
        'text-projection' = Test-Artifact "$ai/Microsoft.Windows.AI.Text.Projection.dll"
    }
    ocr = @{
        'windows-projection' = Test-Artifact "$sdk/Microsoft.Windows.SDK.NET.dll"
        'winrt-runtime' = Test-Artifact "$sdk/WinRT.Runtime.dll"
    }
    ort = @{
        'managed-archive' = Test-Artifact "$feed/microsoft.ml.onnxruntime.managed.1.32.0.nupkg"
        'native-archive' = Test-Artifact "$feed/microsoft.ml.onnxruntime.1.32.0.nupkg"
    }
    ollama = @{
        'adapter-source' = $adapter
        'exe-hint' = Test-Artifact "$programs/Ollama/ollama.exe"
    }
    'llama.cpp' = @{
        'runtime-zip-pin' = Test-Artifact "$examples/larger-model/.local/runtime.zip" '8294E287933D3212AA93A32E1CEB800722BEDE14D9692D405679D4BA77CF05DB'
        'native-x64-host' = $os -eq 'X64' -and $processArch -eq 'X64'
    }
    'lm-studio' = @{
        'adapter-source' = $adapter
        'exe-hint' = Test-Artifact "$programs/LM Studio/LM Studio.exe"
    }
    electron = @{
        'host-source' = Test-Artifact "$examples/electron-image-service/host.cjs"
        'electron-exe-hint' = Test-Artifact "$examples/electron-image-service/node_modules/electron/dist/electron.exe"
    }
    arm64 = @{
        'arm64-os' = $os -eq 'Arm64'
        'arm64-process' = $processArch -eq 'Arm64'
    }
}
Measure-PlatformEvidence $facts | ConvertTo-Json -Depth 5
exit 0
