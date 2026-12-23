#Requires -Version 7.0
# Makes an unsigned ZIP of the built app with its own copy of .NET. Preview only unless you add -Apply.
param([string]$Destination, [switch]$Apply)
$ErrorActionPreference = 'Stop'
$build = Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0'
$local = Join-Path $PSScriptRoot '.local'
$checkout = [IO.Path]::GetFullPath("$PSScriptRoot/../..")
$dotnet = Join-Path $env:ProgramFiles 'dotnet'
$runtime = @('host/fxr/11.0.1', 'shared/Microsoft.NETCore.App/11.0.1')
# dotnet publish leaves these compiled WinUI files out.
$extra = @('App.xbf', 'Shell.xbf', 'Explorer.pri')

foreach ($need in @('Explorer.exe') + $extra) {
    if (!(Test-Path -LiteralPath "$build/$need")) { throw "Build Explorer first. Missing: $need" }
}
foreach ($folder in $runtime) {
    if (!(Test-Path -LiteralPath "$dotnet/$folder")) { throw "Install the x64 .NET SDK 11.0.101. Missing: $folder" }
}
$foundry = Test-Path -LiteralPath "$build/foundry/FoundryWorker.exe"
if ($Destination) {
    if (![IO.Path]::IsPathFullyQualified($Destination) -or $Destination -notmatch '\.zip$') { throw 'Use a full path that ends in .zip.' }
    $Destination = [IO.Path]::GetFullPath($Destination)
    if ($Destination.StartsWith("$checkout\", [StringComparison]::OrdinalIgnoreCase)) { throw 'Choose a folder outside this checkout.' }
    if (Test-Path -LiteralPath $Destination) { throw 'That file already exists. Choose a new name.' }
    if (!(Test-Path -LiteralPath (Split-Path $Destination) -PathType Container)) { throw 'The destination folder does not exist.' }
}

"Local AI Explorer, unsigned ZIP for Windows x64"
"  .NET: 11.0.1 included, so nothing needs to be installed"
"  Foundry Local: $(if ($foundry) { 'included' } else { 'not included, because this build does not have it' })"
"  Models: none included"
"  Left out: scripts for Qwen, MiniLM, MobileNet and ViT-GPT-2. Their buttons are off in this copy."
"  Destination: $(if ($Destination) { $Destination } else { 'not chosen' })"
if (!$Apply) {
    'Preview only. Nothing was written. To make the ZIP, add -Destination C:\folder\explorer.zip -Apply.'
    return
}
if (!$Destination) { throw 'Add -Destination with a full path to a new .zip file.' }

$env:DOTNET_CLI_HOME = "$local/home"
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
$env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
$env:NUGET_PACKAGES = "$local/packages"
$stage = Join-Path ([IO.Path]::GetTempPath()) "explorer-package-$([guid]::NewGuid().ToString('N'))"
$app = Join-Path $stage 'Local AI Explorer'
$finished = $false
try {
    # These apps look for .NET only inside the package.
    dotnet publish "$PSScriptRoot/Explorer.csproj" -c Release --no-build --disable-build-servers -o $app -p:AppHostRelativeDotNet=./dotnet | Out-Null
    if ($LASTEXITCODE) { throw 'Could not collect the app files' }
    foreach ($name in $extra) { Copy-Item -LiteralPath "$build/$name" -Destination $app }
    if ($foundry) {
        dotnet publish "$PSScriptRoot/Workers/Foundry/FoundryWorker.csproj" -c Release --no-build --disable-build-servers -o "$app/foundry" -p:AppHostRelativeDotNet=../dotnet | Out-Null
        if ($LASTEXITCODE) { throw 'Could not collect the Foundry Local files' }
    }
    Get-ChildItem -LiteralPath $app -Recurse -File | Where-Object Extension -in '.pdb', '.lib' | Remove-Item
    foreach ($folder in $runtime) {
        New-Item -ItemType Directory -Force (Split-Path "$app/dotnet/$folder") | Out-Null
        Copy-Item -LiteralPath "$dotnet/$folder" -Destination "$app/dotnet/$folder" -Recurse
    }

    $licenses = New-Item -ItemType Directory "$app/licenses"
    Copy-Item -LiteralPath "$checkout/LICENSE" -Destination "$licenses/Local-AI-Toolkit-LICENSE.txt"
    foreach ($name in 'LICENSE.txt', 'ThirdPartyNotices.txt') { Copy-Item -LiteralPath "$dotnet/$name" -Destination "$licenses/dotnet-$name" }
    $locks = @("$PSScriptRoot/packages.lock.json") + $(if ($foundry) { "$PSScriptRoot/Workers/Foundry/packages.lock.json" })
    foreach ($lock in $locks) {
        foreach ($group in (Get-Content -LiteralPath $lock -Raw | ConvertFrom-Json -AsHashtable).dependencies.Values) {
            foreach ($id in $group.Keys) {
                $folder = "$local/packages/$($id.ToLowerInvariant())/$($group[$id].resolved)"
                Get-ChildItem -LiteralPath $folder -File | Where-Object Name -match 'license|notice' | ForEach-Object {
                    Copy-Item -LiteralPath $_.FullName -Destination "$licenses/$id-$($_.BaseName).txt" -Force
                }
            }
        }
    }
    @'
Local AI Explorer

1. Unzip the whole folder to a place you can write to, such as Documents. Do not run it from inside the ZIP.
2. Open Explorer.exe.

This copy is not signed. Windows may warn you or block it. Only run it if you trust where it came from.
It includes .NET, but no AI models. Foundry Local (Alt+F) uses models already saved on this PC.
The buttons for Qwen, MiniLM, MobileNet and ViT-GPT-2 are off, because they need the source code.
To remove the app, close it and delete this folder. Models are stored elsewhere and stay on this PC.
Licenses are in the licenses folder.

Keep this file. Explorer uses it to know that it is a packaged copy.
'@ | Set-Content -LiteralPath "$app/packaged.txt"

    # The app's own files must not carry the path or name of the person who built them.
    foreach ($file in Get-ChildItem -LiteralPath $app -Recurse -File | Where-Object Name -match '^(Explorer|FoundryWorker|App|Shell)\.') {
        $bytes = [IO.File]::ReadAllBytes($file.FullName)
        foreach ($text in [Text.Encoding]::UTF8.GetString($bytes), [Text.Encoding]::Unicode.GetString($bytes)) {
            if ($text.Contains($checkout, [StringComparison]::OrdinalIgnoreCase) -or $text.Contains($env:USERPROFILE, [StringComparison]::OrdinalIgnoreCase)) {
                throw "$($file.Name) contains a path from this PC"
            }
        }
    }
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $Destination)
    $finished = $true
    "Wrote $Destination"
    "  $('{0:N0}' -f ((Get-Item -LiteralPath $Destination).Length / 1MB)) MB, $(@(Get-ChildItem -LiteralPath $app -Recurse -File).Count) files"
    "  SHA-256 $((Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash)"
    'Unsigned and not published. Review the licenses folder before you share it.'
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    if (!$finished) { 'No ZIP was made. If a partial file is there, delete it before trying again.' }
}
