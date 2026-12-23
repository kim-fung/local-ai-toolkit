#Requires -Version 7.0
# Compatibility entry point: use the same checks and byte stream as the versioned distribution.
param([string]$Destination)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
$version = (Read-Manifest $repo "$PluginRoot/plugin.json").version
$name = "$PluginId-$version.zip"
if (!$Destination) { $Destination = Join-Path $repo "dist/$name" }
$Destination = [IO.Path]::GetFullPath($Destination,$PWD.Path)
if (Test-Path -LiteralPath $Destination) { throw 'Destination already exists. Choose a new ZIP path.' }
if ([IO.Path]::GetExtension($Destination) -ne '.zip') { throw 'Expected a ZIP destination.' }
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('local-ai-toolkit/standalone ' + [guid]::NewGuid())
try {
    & "$PSScriptRoot/package-all.ps1" -Destination $scratch
    [IO.Directory]::CreateDirectory((Split-Path $Destination)) | Out-Null
    [IO.File]::Copy((Join-Path $scratch $name), $Destination, $false)
    "Standalone entry SHA-256: $((Get-FileHash -LiteralPath $Destination).Hash)"
} finally {
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
