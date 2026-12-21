#Requires -Version 7.0
# Read-only. Compare exact filenames and bytes; never extract or execute the input.
param(
    [Parameter(Mandatory)][string]$Directory,
    [string]$ExpectedListHash,
    [switch]$ConsistencyOnly
)
$ErrorActionPreference='Stop'
if ($PSBoundParameters.ContainsKey('ExpectedListHash') -eq [bool]$ConsistencyOnly) {
    throw 'Supply either an independent -ExpectedListHash or explicit -ConsistencyOnly.'
}
. "$PSScriptRoot/collection.ps1"
$repo=Split-Path $PSScriptRoot
$version=(Read-Manifest $repo "$PluginRoot/plugin.json").version
$names=@($SkillFiles.Keys) + @("$PluginId-plugin","$PluginId-catalog") | ForEach-Object { "$_-$version.zip" }
$root=Get-Item -LiteralPath $Directory -Force
if (!$root.PSIsContainer -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'Expected a regular release directory'}
$contents=@(Get-ChildItem -LiteralPath $root.FullName -Force)
if ((Compare-Object ($names + 'SHA256SUMS') $contents.Name -CaseSensitive) -or
    @($contents | Where-Object {$_.PSIsContainer -or ($_.Attributes -band [IO.FileAttributes]::ReparsePoint)}).Count) {throw 'Unexpected release contents'}
$path=Join-Path $root.FullName 'SHA256SUMS'
if ((Get-Item -LiteralPath $path).Length -gt 4096) {throw 'Oversized checksum list'}
$listHash=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
if ($PSBoundParameters.ContainsKey('ExpectedListHash')) {
    if ($ExpectedListHash -notmatch '\A[0-9a-f]{64}\z' -or $ExpectedListHash -ne $listHash) {throw 'Checksum list differs from expected digest'}
} else { Write-Warning 'No independent digest supplied. Checking local consistency only.' }
$lines=@(Get-Content -LiteralPath $path -Encoding utf8)
if ($lines.Count -ne $names.Count) {throw 'Incomplete checksum list'}
$seen=@{}
foreach($line in $lines) {
    if ($line -cnotmatch '\A([0-9A-F]{64})  ([a-z0-9.-]+)\z') {throw 'Malformed checksum entry'}
    $digest,$file=$Matches[1],$Matches[2]
    if ($file -cnotin $names -or $seen.ContainsKey($file)) {throw 'Unexpected or duplicate archive name'}
    $seen[$file]=$true
    if ((Get-FileHash -LiteralPath (Join-Path $root.FullName $file) -Algorithm SHA256).Hash -cne $digest) {throw "Archive mismatch: $file"}
}
if ((Get-FileHash -LiteralPath $path).Hash -cne $listHash) {throw 'Checksum list changed during verification'}
$mode=if($ConsistencyOnly){'LOCAL CONSISTENCY ONLY'}else{'MATCHED EXPECTED DIGEST'}
"${mode}: $($names.Count) $version archives. SHA256SUMS digest: $listHash"
