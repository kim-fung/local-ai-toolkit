#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('local-ai-toolkit/distribution test ' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scratch | Out-Null
try {
    $pack = Join-Path $PSScriptRoot 'package-all.ps1'
    if (!(Test-Path -LiteralPath $pack)) { throw 'Expected a builder for three independent skills, plugin and local marketplace.' }
    $version = (Read-Manifest $repo "$PluginRoot/plugin.json").version
    $catalogName = "local-ai-toolkit-catalog-$version.zip"
    $names = @($catalogName, "local-ai-toolkit-plugin-$version.zip") + @($SkillFiles.Keys | ForEach-Object {"$_-$version.zip"})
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
    Assert-LegalFiles $repo $stage
    Expand-Archive -LiteralPath "$out/$PluginId-plugin-$version.zip" -DestinationPath "$scratch/plugin"
    Assert-Payload "$scratch/plugin/$PluginId" $PluginFiles
    Assert-LegalFiles $repo "$scratch/plugin/$PluginId"
    foreach ($folder in @($stage,"$stage/$PluginRoot") + @($SkillFiles.Keys | ForEach-Object { "$stage/$PluginRoot/skills/$_" })) {
        foreach ($file in 'LICENSE','NOTICE.md') {
            $path = Join-Path $folder $file
            [IO.File]::AppendAllText($path,"`n")
            try { Assert-Collection $stage; throw 'Altered legal file accepted' }
            catch { if ($_.Exception.Message -notlike 'Legal file mismatch:*') { throw } }
            Remove-Item -LiteralPath $path
            try { Assert-Collection $stage; throw 'Missing legal file accepted' }
            catch { if ($_.Exception.Message -notlike 'Missing:*') { throw } }
            Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $path
        }
    }
    $roots = '.opencode/skills','.github/skills','.agents/skills','.claude/skills'
    foreach ($parent in $roots) {
        foreach ($id in $SkillFiles.Keys) {
            Expand-Archive -LiteralPath "$out/$id-$version.zip" -DestinationPath "$scratch/$parent" -Force
            Assert-Payload "$scratch/$parent/$id" $SkillFiles[$id]
            & "$PSScriptRoot/verify-installed.ps1" -Folder "$scratch/$parent/$id" | Out-Null
        }
    }
    $installed="$scratch/.opencode/skills/$PluginId"
    foreach ($file in 'LICENSE','NOTICE.md') {
        $path = Join-Path $installed $file
        [IO.File]::AppendAllText($path,"`n")
        try { & "$PSScriptRoot/verify-installed.ps1" -Folder $installed; throw 'Altered legal file accepted' }
        catch { if ($_.Exception.Message -notlike 'Changed file:*') { throw } }
        Remove-Item -LiteralPath $path
        try { & "$PSScriptRoot/verify-installed.ps1" -Folder $installed; throw 'Missing legal file accepted' }
        catch { if ($_.Exception.Message -notlike 'Missing:*') { throw } }
        Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $path
    }
    if ($IsWindows) {
        $alias=Join-Path $scratch 'linked-parent'
        New-Item -ItemType Junction -Path $alias -Target "$scratch/.opencode/skills" | Out-Null
        try {
            try { & "$PSScriptRoot/verify-installed.ps1" -Folder "$alias/$PluginId"; throw 'Linked ancestor accepted' }
            catch { if ($_.Exception.Message -ne 'Linked ancestor of installed folder') { throw } }
        } finally { Remove-Item -LiteralPath $alias -Force }
    }
    $guide="$installed/references/selection.md"
    Add-Content -LiteralPath $guide -Value 'stale'
    try { & "$PSScriptRoot/verify-installed.ps1" -Folder $installed; throw 'Stale guide accepted' }
    catch { if ($_.Exception.Message -notlike 'Changed file:*') { throw } }
    Remove-Item -LiteralPath $guide
    try { & "$PSScriptRoot/verify-installed.ps1" -Folder $installed; throw 'Missing guide accepted' }
    catch { if ($_.Exception.Message -notlike 'Missing:*') { throw } }
    try { & $pack -Destination $out; throw 'An existing release directory was overwritten.' }
    catch { if ($_.Exception.Message -notlike 'Destination already exists*') { throw } }
    $verify=Join-Path $PSScriptRoot 'verify-release.ps1'
    $listHash=(Get-FileHash -LiteralPath "$scratch/first/SHA256SUMS").Hash
    & $verify -Directory $out -ExpectedListHash $listHash
    function Reject-Release($message, $options=@{ConsistencyOnly=$true}) {
        try { & $verify -Directory $out @options -WarningAction SilentlyContinue | Out-Null }
        catch { if ($_.Exception.Message.StartsWith($message)) {return}; throw }
        throw "Accepted damaged release: $message"
    }
    Reject-Release 'Checksum list differs' @{ExpectedListHash=('0'*64)}
    Reject-Release 'Supply either' @{}
    Reject-Release 'Supply either' @{ExpectedListHash=$listHash;ConsistencyOnly=$true}
    & $verify -Directory $out -ConsistencyOnly -WarningAction SilentlyContinue
    $list=Join-Path $out 'SHA256SUMS'
    $original=[IO.File]::ReadAllBytes($list)
    $record[0]=$record[1]
    Set-Content -LiteralPath $list -Value $record
    Reject-Release 'Unexpected or duplicate'
    $record[0]=$record[0].Replace('  ','  ../')
    Set-Content -LiteralPath $list -Value $record
    Reject-Release 'Malformed checksum'
    [IO.File]::WriteAllBytes($list,$original)
    Add-Content -LiteralPath "$out/$catalogName" -Value 'mutation'
    Reject-Release 'Archive mismatch' @{ExpectedListHash=$listHash}
    Set-Content -LiteralPath "$out/unexpected.txt" -Value 'extra'
    Reject-Release 'Unexpected release contents'
    'PASS: two builds, five matching archives, four extraction layouts, no overwrite.'
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
