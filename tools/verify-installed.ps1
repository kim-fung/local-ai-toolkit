#Requires -Version 7.0
# Compare a selected folder against the matching trusted checkout. Never execute it.
param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/collection.ps1"
$root=Get-Item -LiteralPath $Folder -Force
if (!$root.PSIsContainer -or $root.Name -cnotin $SkillFiles.Keys) { throw 'Choose a known skill folder containing SKILL.md' }
$id=$root.Name
for ($parent=$root.Parent; $parent; $parent=$parent.Parent) {
    if ($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Linked ancestor of installed folder'}
}
$expected=$SkillFiles[$id]
$source=Join-Path (Split-Path $PSScriptRoot) "$PluginRoot/skills/$id"
if ($root.FullName -eq [IO.Path]::GetFullPath($source)) {throw 'Select an installed copy outside the source folder'}
Assert-Payload $source $expected
Assert-LegalFiles (Split-Path $PSScriptRoot) $source
Assert-Payload $root.FullName $expected
foreach ($file in $expected) {
    $reference=(Get-FileHash -LiteralPath (Join-Path $source $file)).Hash
    $actual=(Get-FileHash -LiteralPath (Join-Path $root.FullName $file)).Hash
    if ($reference -cne $actual) { throw "Changed file: $id/$file. Preserve local changes before updating." }
}
"PASS: $id matches all $($expected.Count) files in this checkout. Verify the active host path separately."
