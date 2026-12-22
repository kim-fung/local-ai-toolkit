#Requires -Version 7.0
param([switch]$CheckInventory)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot

function Assert-Package([string]$Folder) {
    # The preview deliberately uses a small, single-line frontmatter subset.
    $id = Split-Path $Folder -Leaf
    if ($id -cnotin $SkillFiles.Keys) { throw "Unknown skill: $id" }
    $files = $SkillFiles[$id]
    Assert-Payload $Folder $files
    Assert-LegalFiles $repo $Folder
    $entryText = Get-Content -LiteralPath (Join-Path $Folder 'SKILL.md') -Raw
    if ($entryText -cnotmatch '\A---\r?\nname: ([a-z0-9-]+)\r?\ndescription: ([^\r\n]+)\r?\n---\r?\n' -or $Matches[1] -cne $id) { throw 'Invalid entry metadata' }
    $description = $Matches[2]
    if ($description.Length -gt 300 -or $description -match ': | #' -or $description -notmatch 'Use (when|for)' -or $description -notmatch 'Not for') { throw 'Ambiguous or oversized trigger' }
    if (($entryText -split '\s+').Count -gt 900) { throw 'Entry exceeds local word budget' }
    foreach ($file in $files) {
        $text = Get-Content -LiteralPath (Join-Path $Folder $file) -Raw
        if (!$text.Trim() -or $text -match '(?i)[a-z]:[\\/]Users[\\/]|local-only[/\\]|internal-only[/\\]|[/\\]private-data[/\\]') { throw "Empty or private reference: $file" }
        if ($file -cin $LegalFiles) { continue } # Distribution texts, not instructional resources.
        if ($file -cne 'SKILL.md' -and !$entryText.Contains("]($file)")) { throw "Unreachable: $file" }
        if ($file -notlike '*.md') { continue }
        if ($text -match '(?m)^\s*\[[^\]]+\]:|\]\s*\[|<\s*(a|img)\s') { throw "Unsupported link syntax: $file" }
        if ($file -cne 'SKILL.md' -and $text -notmatch '\b20\d\d-\d\d-\d\d\b') { throw "Missing source date: $file" }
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

Assert-Collection $repo
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('windows-local-ai/skill check ' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
try {
  foreach ($skill in $SkillFiles.Keys) {
    $root = Join-Path $repo "$PluginRoot/skills/$skill"
    $copy = Join-Path $scratch $skill
    Assert-Package $root
    Copy-Item -LiteralPath $root -Destination $copy -Recurse -Force
    Assert-Package $copy
    $md = Join-Path $copy 'SKILL.md'
    $original = Get-Content -LiteralPath $md -Raw
    Set-Content -LiteralPath $md -Value ($original + "`n[escape](../other/SKILL.md)")
    Expect-Rejection $copy 'Invalid link:'
    Set-Content -LiteralPath $md -Value ($original + "`n[guide][external]`n`n[external]: ../outside.md")
    Expect-Rejection $copy 'Unsupported link syntax:'
    Set-Content -LiteralPath $md -Value ($original.Replace('name: windows-local-ai','name: wrong'))
    Expect-Rejection $copy 'Invalid entry metadata'
    Set-Content -LiteralPath $md -Value ($original + "`nlocal-only/example")
    Expect-Rejection $copy 'Empty or private reference:'
    Set-Content -LiteralPath $md -Value $original -NoNewline
    Rename-Item -LiteralPath (Join-Path $copy $SkillFiles[$skill][1]) -NewName 'missing.md'
    Expect-Rejection $copy 'Missing:'
    "PASS: $skill standalone copy; rejected parent link, indirect link, wrong name, private marker and missing reference."
  }
  $stage = Join-Path $scratch 'catalog'
  foreach ($file in $CatalogPayload) {
    $dest = Join-Path $stage $file
    [IO.Directory]::CreateDirectory((Split-Path $dest)) | Out-Null
    Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $dest
  }
  Assert-Collection $stage
  function Expect-ManifestFailure($Name, $Patch, $Prefix) {
    $target = Join-Path $stage $Name
    $original = Get-Content -LiteralPath $target -Raw
    $data = $original | ConvertFrom-Json
    & $Patch $data
    try {
        $data | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $target
        try { Assert-Collection $stage } catch {
            if ($_.Exception.Message.StartsWith($Prefix)) { return }
            throw
        }
        throw "Malformed manifest accepted: $Name ($Prefix)"
    } finally { Set-Content -LiteralPath $target -Value $original -NoNewline }
  }
  Expect-ManifestFailure '.agents/plugins/marketplace.json' { param($c) $c.interface.displayName='' } 'Invalid catalog display'
  Expect-ManifestFailure '.agents/plugins/marketplace.json' { param($c) $c.plugins[0].category=1 } 'Invalid catalog display'
  Expect-ManifestFailure '.agents/plugins/marketplace.json' { param($c) $c.plugins[0].source.path=@() } 'Catalog source mismatch:'
  Expect-ManifestFailure '.agents/plugins/marketplace.json' { param($c) $c.plugins[0].policy.installation=@('AVAILABLE') } 'Catalog source mismatch:'
  Expect-ManifestFailure '.github/plugin/marketplace.json' { param($c) $c.plugins[0].source=@() } 'Catalog source mismatch:'
  Expect-ManifestFailure '.claude-plugin/marketplace.json' { param($c) $c.plugins[0].name=@() } 'Catalog identity mismatch:'
  Expect-ManifestFailure "$PluginRoot/plugin.json" { param($c) $c.keywords[0]=42 } 'Invalid plugin identity'
  Expect-ManifestFailure "$PluginRoot/plugin.json" { param($c) $c.version='1.0.0' } 'Invalid plugin identity'
  foreach ($file in $CatalogFiles) {
    $target=Join-Path $stage $file
    $original=Get-Content -LiteralPath $target -Raw
    Set-Content -LiteralPath $target -Value ($original.Replace("./$PluginRoot",'../wrong'))
    try { Assert-Collection $stage; throw 'Escaped catalog source accepted' } catch { if ($_.Exception.Message -notlike 'Catalog source mismatch:*'){ throw } }
    Set-Content -LiteralPath $target -Value $original -NoNewline
  }
  $manifest=Join-Path $stage "$PluginRoot/.claude-plugin/plugin.json"
  $wrong=Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
  $wrong.version='0.0.0-invalid'
  $wrong | ConvertTo-Json | Set-Content -LiteralPath $manifest
  try { Assert-Collection $stage; throw 'Version mismatch accepted' } catch { if ($_.Exception.Message -ne 'Plugin mismatch: version'){throw} }
  'PASS: manifests and catalog sources; rejected path escapes and a version mismatch.'
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
& (Join-Path $PSScriptRoot 'test-inventory.ps1') -Inspect:$CheckInventory
