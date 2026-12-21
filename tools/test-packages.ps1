#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('windows-local-ai/distribution test ' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
try {
    $pack = Join-Path $PSScriptRoot 'package-all.ps1'
    if (!(Test-Path -LiteralPath $pack)) { throw 'Expected a builder for three independent skills, plugin and local marketplace.' }
    $version = (Read-Manifest $repo "$PluginRoot/plugin.json").version
    $catalogName = "windows-local-ai-catalog-$version.zip"
    $names = @($catalogName, "windows-local-ai-plugin-$version.zip") + @($SkillFiles.Keys | ForEach-Object {"$_-$version.zip"})
    $digests = @{}
    foreach ($batch in 'first','[second]/release') {
        $out = Join-Path $scratch $batch
        & $pack -Destination $out
        $archives = @(Get-ChildItem -LiteralPath $out -File -Filter '*.zip')
        if (Compare-Object $names $archives.Name -CaseSensitive) { throw 'Wrong archive set' }
        $record = Get-Content -LiteralPath "$out/SHA256SUMS" -Encoding utf8
        if ($record.Count -ne $names.Count) { throw 'Checksum list length mismatch' }
        foreach ($zip in $archives) {
            $hash = (Get-FileHash -LiteralPath $zip.FullName).Hash
            if ("$hash  $($zip.Name)" -cnotin $record) { throw "Checksum missing: $($zip.Name)" }
            if ($batch -eq 'first') { $digests[$zip.Name] = $hash }
            elseif ($hash -cne $digests[$zip.Name]) { throw "Different builds: $($zip.Name)" }
        }
    }
    $legacy = Join-Path $scratch 'entry only.zip'
    & (Join-Path $PSScriptRoot 'package-skill.ps1') -Destination $legacy
    if ((Get-FileHash -LiteralPath $legacy).Hash -cne $digests["$PluginId-$version.zip"]) { throw 'Standalone packaging command diverged.' }
    $stage = Join-Path $scratch 'unpack'
    Expand-Archive -LiteralPath "$out/$catalogName" -DestinationPath $stage
    Assert-Collection $stage
    $roots = '.opencode/skills','.github/skills','.agents/skills','.claude/skills'
    foreach ($parent in $roots) {
        foreach ($id in $SkillFiles.Keys) {
            Expand-Archive -LiteralPath "$out/$id-$version.zip" -DestinationPath "$scratch/$parent" -Force
            Assert-Payload "$scratch/$parent/$id" $SkillFiles[$id]
        }
    }
    try { & $pack -Destination $out; throw 'An existing release directory was overwritten.' }
    catch { if ($_.Exception.Message -notlike 'Destination already exists*') { throw } }
    'PASS: two builds, five matching archives, four extraction layouts, no overwrite.'
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
