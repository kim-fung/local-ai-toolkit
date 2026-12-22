#Requires -Version 7.0
param([string]$Destination)

$ErrorActionPreference = 'Stop'
Write-Warning 'Local packaging only. Publication is blocked. Review docs/distribution.md before any transfer.'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
Assert-Collection $repo
$version = (Read-Manifest $repo "$PluginRoot/plugin.json").version
if (!$Destination) { $Destination = Join-Path $repo "dist/$version" }
$Destination = [IO.Path]::GetFullPath($Destination,$PWD.Path)
if (Test-Path -LiteralPath $Destination) { throw 'Destination already exists. Choose a new release directory.' }
& "$PSScriptRoot/check-skill.ps1"

# Pin the same Git snapshot for all packages even if another commit lands mid-build.
$commit = git -C $repo rev-parse --verify HEAD
if ($LASTEXITCODE) { throw 'A committed Git tree is required.' }
# Use a constant timestamp and tree objects to avoid volatile history, commit IDs and clock time.
$stamp = '2000-01-01T00:00:00Z'
$parent = Split-Path $Destination
[IO.Directory]::CreateDirectory($parent) | Out-Null
$work = Join-Path $parent ('.build-' + [guid]::NewGuid())
$release = Join-Path $work 'out'
New-Item -ItemType Directory -Path $release | Out-Null

function Export-Checked([string]$Name, [string]$Tree, [string]$Prefix, [string[]]$Files) {
    $path = Join-Path $release "$Name-$version.zip"
    $snapshot = if ($Tree) { "${commit}:$Tree" } else { "${commit}^{tree}" }
    $base = if ($Tree) { Join-Path $repo $Tree } else { $repo }
    $argsList = @('archive','--format=zip',"--mtime=$stamp",'-o',$path)
    if ($Prefix) { $argsList += "--prefix=$Prefix/" }
    # Only archive reviewed paths. Never include arbitrary checkout or evaluation data.
    $argsList += @($snapshot,'--') + $Files
    git -C $repo -c core.autocrlf=false @argsList
    if ($LASTEXITCODE) { throw "Could not archive $Name. Commit intended inputs first." }
    $target = Join-Path $work $Name
    Expand-Archive -LiteralPath $path -DestinationPath $target
    if ($Prefix) { $target = Join-Path $target $Prefix }
    Assert-Payload $target $Files
    foreach ($file in $Files) {
        $a = Get-FileHash -LiteralPath (Join-Path $base $file)
        $b = Get-FileHash -LiteralPath (Join-Path $target $file)
        if ($a.Hash -cne $b.Hash) { throw "$Name differs from committed input: $file" }
    }
    if (!$Tree) { Assert-Collection $target }
}

try {
    foreach ($id in $SkillFiles.Keys) {
        Export-Checked $id "$PluginRoot/skills/$id" $id $SkillFiles[$id]
    }
    Export-Checked "$PluginId-plugin" $PluginRoot $PluginId $PluginFiles
    Export-Checked "$PluginId-catalog" '' '' $CatalogPayload
    $archives = @(Get-ChildItem -LiteralPath $release -File -Filter '*.zip' | Sort-Object Name)
    if ($archives.Count -ne ($SkillFiles.Count + 2)) { throw 'Incomplete release; refusing to emit checksums.' }
    $checksums = $archives | ForEach-Object {
        "$((Get-FileHash -LiteralPath $_.FullName).Hash)  $($_.Name)"
    }
    [IO.File]::WriteAllText((Join-Path $release 'SHA256SUMS'), ($checksums -join "`n") + "`n")
    [IO.Directory]::Move($release,$Destination)
    "Verified $($checksums.Count) packages in $Destination"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
