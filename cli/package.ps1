#Requires -Version 7.4
# Packs the committed files as a .NET tool. Publishes and installs nothing.
param([Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$Destination = [IO.Path]::GetFullPath($Destination, $PWD.Path)
if (Test-Path -LiteralPath $Destination) { throw 'Destination already exists. Choose a new folder.' }
if (git -C $repo status --porcelain) { throw 'Commit or set aside your changes first. The package holds committed files only.' }
$work = [IO.Directory]::CreateTempSubdirectory('lait-tool-').FullName
try {
    git -C $repo -c core.autocrlf=false archive --format=zip -o "$work/files.zip" 'HEAD^{tree}'
    if ($LASTEXITCODE) { throw 'Could not read the committed files.' }
    Expand-Archive -LiteralPath "$work/files.zip" -DestinationPath "$work/files"
    dotnet pack "$PSScriptRoot/lait.csproj" -c Release --disable-build-servers --artifacts-path "$work/build" -o "$work/out" "-p:ToolkitFiles=$work/files"
    if ($LASTEXITCODE) { throw 'Packing failed.' }
    Copy-Item -LiteralPath "$work/out" -Destination $Destination -Recurse
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
Get-ChildItem -LiteralPath $Destination -File | ForEach-Object { "$((Get-FileHash -LiteralPath $_.FullName).Hash)  $($_.Name)" }