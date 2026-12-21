#Requires -Version 7.0
param([string]$Destination = (Join-Path $PSScriptRoot '../dist/windows-local-ai-preview.zip'))

$ErrorActionPreference = 'Stop'
$destination = [IO.Path]::GetFullPath($Destination, $PWD.Path)
if (Test-Path -LiteralPath $destination) { throw 'Choose a new destination; existing files will not be replaced.' }
if ([IO.Path]::GetExtension($destination) -ne '.zip') { throw 'Expected a ZIP destination.' }
& (Join-Path $PSScriptRoot 'check-skill.ps1')
$repo = Split-Path $PSScriptRoot
$relative = 'plugins/windows-local-ai/skills/windows-local-ai'
$source = Join-Path $repo $relative
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('windows-local-ai/skill archive ' + [guid]::NewGuid())
$zip = Join-Path $scratch 'artifact.zip'
New-Item -ItemType Directory -Path $scratch | Out-Null
try {
    # Archiving a subtree omits the repository root's .gitattributes.
    $stamp = git -C $repo log -1 --format=%cI -- $relative
    if ($LASTEXITCODE -or !$stamp) { throw 'Could not resolve the committed skill timestamp.' }
    git -C $repo -c core.autocrlf=false archive --format=zip --mtime=$stamp --prefix=windows-local-ai/ -o $zip "HEAD:$relative"
    if ($LASTEXITCODE) { throw 'Commit the skill before packaging it.' }
    $expanded = Join-Path $scratch 'expanded'
    Expand-Archive -LiteralPath $zip -DestinationPath $expanded
    function Get-Manifest([string]$Base, [string]$Prefix) {
        Get-ChildItem -LiteralPath $Base -Force -File -Recurse | ForEach-Object {
            $path = [IO.Path]::GetRelativePath($Base, $_.FullName).Replace('\','/')
            "$Prefix$path $((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
        }
    }
    $expected = Get-Manifest $source 'windows-local-ai/'
    $actual = Get-Manifest $expanded ''
    if (Compare-Object $expected $actual -CaseSensitive) { throw 'Archive differs from the working skill. Check uncommitted changes and line endings.' }
    $probe = Join-Path $expanded 'windows-local-ai/scripts/inspect-windows.ps1'
    $default = & pwsh -NoProfile -NonInteractive -File $probe
    if ($LASTEXITCODE -ne 0 -or $default -cne '{"status":"not-requested"}') { throw 'Unexpected inventory default.' }
    [IO.Directory]::CreateDirectory((Split-Path $destination)) | Out-Null
    [IO.File]::Copy($zip, $destination, $false)
    "Verified $($actual.Count) files. SHA-256: $((Get-FileHash -LiteralPath $destination).Hash)"
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
