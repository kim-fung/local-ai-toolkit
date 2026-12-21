#Requires -Version 7.0
param([switch]$CheckInventory)

$ErrorActionPreference = 'Stop'
$root = Join-Path (Split-Path $PSScriptRoot) 'plugins/windows-local-ai/skills/windows-local-ai'
$files = @('SKILL.md','references/selection.md','references/integration.md','references/proof.md','scripts/inspect-windows.ps1')

function Assert-Package([string]$Folder) {
    # The preview deliberately uses a small, single-line frontmatter subset.
    foreach ($name in $files) {
        if (!(Test-Path -LiteralPath (Join-Path $Folder $name) -PathType Leaf)) { throw "Missing: $name" }
    }
    $entries = Get-ChildItem -Force -Recurse -LiteralPath $Folder
    foreach ($entry in $entries) {
        $relative = [IO.Path]::GetRelativePath($Folder, $entry.FullName).Replace('\','/')
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked resource: $relative" }
        if ($entry.PSIsContainer) {
            if ($relative -cnotin 'references','scripts') { throw "Unexpected folder: $relative" }
        } elseif ($relative -cnotin $files) { throw "Unexpected file: $relative" }
    }
    $entryText = Get-Content -LiteralPath (Join-Path $Folder 'SKILL.md') -Raw
    if ($entryText -cnotmatch '\A---\r?\nname: windows-local-ai\r?\ndescription: ([^\r\n]+)\r?\n---\r?\n') { throw 'Invalid entry metadata' }
    $description = $Matches[1]
    if ($description.Length -gt 300 -or $description -match ': | #' -or $description -notmatch 'Use (when|for)' -or $description -notmatch 'Not for') { throw 'Ambiguous or oversized trigger' }
    if (($entryText -split '\s+').Count -gt 900) { throw 'Entry exceeds local word budget' }
    foreach ($file in $files) {
        $text = Get-Content -LiteralPath (Join-Path $Folder $file) -Raw
        if (!$text.Trim() -or $text -match '(?i)[a-z]:[\\/]Users[\\/]|local-only[/\\]|internal-only[/\\]|[/\\]private-data[/\\]') { throw "Empty or private reference: $file" }
        if ($file -cne 'SKILL.md' -and !$entryText.Contains("]($file)")) { throw "Unreachable: $file" }
        if ($file -notlike '*.md') { continue }
        if ($text -match '(?m)^\s*\[[^\]]+\]:|\]\s*\[|<\s*(a|img)\s') { throw "Unsupported link syntax: $file" }
        foreach ($match in [regex]::Matches($text,'\]\(([^)]+)\)')) {
            $target = $match.Groups[1].Value
            if ($target.StartsWith('https://')) { continue }
            if ($file -cne 'SKILL.md' -or $target -cnotin $files -or $target -ceq 'SKILL.md') { throw "Invalid link: $target" }
        }
    }
}

function Expect-Rejection($Folder, $Prefix) {
    try { Assert-Package $Folder } catch {
        if ($_.Exception.Message.StartsWith($Prefix)) { return }
        throw
    }
    throw "Invalid copy accepted: $Prefix"
}

Assert-Package $root
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('windows-local-ai/skill check ' + [guid]::NewGuid())
$copy = Join-Path $scratch 'windows-local-ai'
New-Item -ItemType Directory -Path $scratch | Out-Null
try {
    Copy-Item -LiteralPath $root -Destination $copy -Recurse -Force
    Assert-Package $copy
    $md = Join-Path $copy 'SKILL.md'
    $original = Get-Content $md -Raw
    Set-Content $md ($original + "`n[escape](../other/SKILL.md)")
    Expect-Rejection $copy 'Invalid link:'
    Set-Content $md ($original + "`n[guide][external]`n`n[external]: ../outside.md")
    Expect-Rejection $copy 'Unsupported link syntax:'
    Set-Content $md ($original.Replace('name: windows-local-ai','name: wrong'))
    Expect-Rejection $copy 'Invalid entry metadata'
    Set-Content $md ($original + "`nlocal-only/example")
    Expect-Rejection $copy 'Empty or private reference:'
    Set-Content $md $original -NoNewline
    Rename-Item -LiteralPath (Join-Path $copy 'references/proof.md') -NewName 'missing.md'
    Expect-Rejection $copy 'Missing:'
    'PASS: standalone copy; rejected parent link, indirect link, wrong name, private marker and missing reference.'
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
& (Join-Path $PSScriptRoot 'test-inventory.ps1') -Inspect:$CheckInventory
