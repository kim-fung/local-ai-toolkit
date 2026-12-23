#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'Archive adoption requires Windows.' }
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
$version = (Read-Manifest $repo "$PluginRoot/plugin.json").version
$temp = [IO.Path]::GetTempPath()
if ($temp -notmatch '^[a-z]:\\' -or [IO.DriveInfo]::new($temp.Substring(0,3)).DriveType -ne 'Fixed') {
    throw 'Choose a temporary directory on a local fixed drive.'
}
$scratch = Join-Path $temp ("adoption " + [guid]::NewGuid())
$release = Join-Path $scratch "dist/$version"
$project = Join-Path $scratch 'Sample project'
$parent = Join-Path $project '.opencode/skills'
$verify = Join-Path $PSScriptRoot 'verify-installed.ps1'

function Assert-Refused([scriptblock]$Run, [string]$Prefix) {
    try { & $Run | Out-Null }
    catch {
        if ($_.Exception.Message.StartsWith($Prefix, [StringComparison]::Ordinal)) { return }
        throw
    }
    throw "Expected refusal: $Prefix"
}

New-Item -ItemType Directory -Path $scratch | Out-Null
try {
    & "$PSScriptRoot/package-all.ps1" -Destination $release
    & "$PSScriptRoot/verify-release.ps1" -Directory $release -ConsistencyOnly
    New-Item -ItemType Directory -Path $project | Out-Null
    foreach ($id in $SkillFiles.Keys) {
        $folder = Join-Path $parent $id
        if (Test-Path -LiteralPath $folder) { throw "Review the existing skill first: $id" }
        Expand-Archive -LiteralPath "$release/$id-$version.zip" -DestinationPath $parent
        & $verify -Folder $folder
        Assert-LegalFiles $repo $folder
    }

    # Matching bytes do not confer managed ownership. Check all siblings after the refusals.
    foreach ($id in $SkillFiles.Keys) {
        Assert-Refused {
            & "$PSScriptRoot/manage-project.ps1" -Project $project -HostName OpenCode -Skill $id -Action Install -Apply
        } 'Unmanaged installation.'
    }
    if (Test-Path -LiteralPath "$project/.local-ai-toolkit") { throw 'Unexpected manager history.' }
    foreach ($id in $SkillFiles.Keys) { & $verify -Folder (Join-Path $parent $id) | Out-Null }

    $diagnosis = Join-Path $parent 'local-ai-toolkit-verify'
    $migration = Join-Path $parent 'local-ai-toolkit-migrate'
    Add-Content -LiteralPath "$diagnosis/SKILL.md" -Value 'local edit'
    Assert-Refused { & $verify -Folder $diagnosis } 'Changed file: local-ai-toolkit-verify/SKILL.md.'
    Remove-Item -LiteralPath "$migration/references/transitions.md"
    Assert-Refused { & $verify -Folder $migration } 'Missing: references/transitions.md'
    & $verify -Folder (Join-Path $parent $PluginId) | Out-Null
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
"PASS: $version standalone adoption, unmanaged protection and companion drift checks."
