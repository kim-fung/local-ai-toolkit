#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param(
    [switch]$Preview,
    [switch]$RunLocal,
    [ValidateSet('SelfTest','Evaluate','Init','Build','Search','Update','Delete','Revoke','Rollback')]
    [string]$Action='SelfTest',
    [ValidateSet('Lexical','FP32','Compact')][string]$Model='Lexical',
    [ValidateSet('Lexical','Semantic','Hybrid')][string]$Method,
    [ValidateRange(1,72)][int]$Probe=1,
    [string]$Threshold,
    [string]$Id='-',
    [ValidatePattern('\A[a-zA-Z0-9-]{1,40}\z')][string]$Store='demo'
)
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
. "$PSScriptRoot/storage.ps1"
if ($Preview) {
    if ($RunLocal) {Block 'omit -RunLocal for preview'}
    Get-ModelHint $Model
    return
}
if (!$RunLocal) {Block "opt-in required (-RunLocal). $(Get-ModelHint $Model)"}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {Block 'requires Windows x64 PowerShell 7'}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
$Action=$Action.ToLowerInvariant()
if ($PSBoundParameters.ContainsKey('Threshold')) {
    if ($Action -ne 'search') {Block '-Threshold is for Search only'}
    if ($Threshold -cnotmatch '\A(?:0|0?\.[0-9]+|1(?:\.0+)?)\z') {Block 'use a decimal threshold from 0 through 1'}
}
$Model=$Model.ToLowerInvariant()
$actual=$Model -ne 'lexical'
if ($actual -and $Action -notin 'init','build','evaluate','search') {Block 'omit -Model for this action'}
if ($Model -eq 'compact' -and ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {Block 'Compact requires AVX2'}
if (!$Method) { $Method=if ($actual) {'hybrid'} else {'lexical'} }
if (!$actual -and $Method -ne 'lexical') {Block 'select FP32 or Compact'}
if ($Action -in 'update','delete','revoke' -and $Id -cnotmatch '\A((Birch|Cedar|Maple|Pine|Willow|Oak)-[01][0-9]|Z-copy)\z') {Block 'select a synthetic document ID'}
if ($Action -notin 'update','delete','revoke') { $Id='-' }
trap {Block (Get-StorageError $_)}
$base=Get-DocumentBase
$temp=Join-Path $base "document-run-$([guid]::NewGuid())"
Assert-LocalRuntimePath $temp
New-Item -ItemType Directory -Path $temp | Out-Null
try {
    if ($actual) {
        $pack=Resolve-AssetRoot "$base/models"
        $task=if ($Model -eq 'compact') {'Compact'} else {'Retrieval'}
        foreach ($item in (Select-Assets $task)) {
            $original=Join-Path $pack $item.name
            $local=Join-Path $temp $item.name
            try {Assert-Asset $item $original} catch {Block "$(Get-StorageError $_). $(Get-ModelHint $Model)"}
            [IO.File]::Copy($original,$local,$false)
            Assert-Asset $item $local
        }
    }
    $root=if ($Action -in 'evaluate','selftest') {"$temp/state"} else {"$base/documents-$Store"}
    $root=Resolve-AssetRoot $root
    if ($Action -in 'init','evaluate','selftest') {
        if (Test-Path -LiteralPath $root) {Block 'store exists; use Build or choose a fresh -Store'}
        New-Item -ItemType Directory -Path "$temp/state" | Out-Null
    } else {
        if (!(Test-Path -LiteralPath $root -PathType Container)) {Block 'missing store; use Init'}
        foreach ($name in 'catalog.bin','index.bin','lease') {
            $path=Join-Path $root $name
            Assert-LocalRuntimePath $path
            $file=Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
            if ($file -and ($file.PSIsContainer -or $file.LinkType)) {Block 'linked or invalid state file'}
        }
    }
    $encoder="$PSScriptRoot/../pretrained/Retrieval.cs"
    $hash=(Get-FileHash -LiteralPath $encoder -Algorithm SHA256).Hash
    $sources=@("$PSScriptRoot/Program.cs","$PSScriptRoot/Fixtures.cs","$PSScriptRoot/Search.cs","$PSScriptRoot/Store.cs","$PSScriptRoot/Tests.cs",$encoder)
    $appArgs=@($Action,$Model,$root,$Id,$Method.ToLowerInvariant(),$Probe,$hash)
    if ($PSBoundParameters.ContainsKey('Threshold')) { $appArgs += $Threshold }
    Invoke-CachedRuntime -Work $temp -AppArgs $appArgs -Sources $sources
} finally {Remove-Item -LiteralPath $temp -Recurse -Force}
