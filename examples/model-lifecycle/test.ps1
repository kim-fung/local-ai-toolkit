#Requires -Version 7.0
param([switch]$Apply)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../pretrained/assets.ps1"
$name=[guid]::NewGuid().ToString('N')
$base=Resolve-AssetRoot (Join-Path ([IO.Path]::GetTempPath()) 'windows-local-ai')
$root=Resolve-AssetRoot "$base/packs-$name"
$docs=Resolve-AssetRoot "$base/documents-$name"
if ((Test-Path -LiteralPath $root) -or (Test-Path -LiteralPath $docs)) {throw 'Test store exists'}
function Check([string[]]$Arguments,[int]$Code,[string]$Pattern) {
    $lines=& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -Store $name @Arguments 2>&1
    if ($LASTEXITCODE -ne $Code -or ($lines -join "`n") -notmatch $Pattern) {throw "Unexpected exit $LASTEXITCODE or output: $lines"}
}
function Documents([string[]]$Arguments) {
    & pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/../document-search/run.ps1" -RunLocal -Store $name @Arguments
    if ($LASTEXITCODE) {throw 'Fixture build failed'}
}
Check @() 0 'active=none'
Check @('-Action','Stage','-Model','FP32') 2 'require -Apply'
Check @('-Action','Rollback') 2 'require -Apply'
Check @('-Apply') 2 'read-only'
if ((Test-Path -LiteralPath $root) -or (Test-Path -LiteralPath $docs)) {throw 'Read-only check wrote state'}
Write-Output 'PASS: empty status and opt-in controls'
if (!$Apply) {return}
if (!$IsWindows) {throw 'Disposable document builds require Windows x64'}
$stage=@('-Action','Stage','-Apply','-Model')
$activate=@('-Action','Activate','-Apply','-Model')
$back=@('-Action','Rollback','-Apply')
try {
    Documents @('-Action','Init','-Model','FP32')
    Check ($stage+'Compact') 2 'Incompatible index'
    Check ($stage+'FP32') 0 'staged=fp32-'
    Check ($stage+'FP32') 2 'Immutable'
    Check @('-Action','Validate','-Model','FP32') 0 'validated=fp32-'
    Check ($activate+'FP32') 0 'active=fp32-'
    Check $back 2 'No previous'
    Documents @('-Action','Build','-Model','Compact')
    Check ($stage+'Compact') 0 'active=fp32-'
    $fp=(Get-ChildItem -LiteralPath $root -Directory -Filter 'fp32-*').FullName
    $small=(Get-ChildItem -LiteralPath $root -Directory -Filter 'compact-*').FullName
    $original=(Get-FileHash -LiteralPath "$root/current").Hash
    $pointer=[IO.File]::ReadAllText("$root/current")
    [IO.File]::WriteAllText("$root/current",$pointer.Replace('fp32','compact'))
    Check @() 2 'Pointer drift'
    [IO.File]::WriteAllText("$root/current",$pointer)
    $lease=[IO.File]::Open("$root/lease",'Open','Read','None')
    try {Check ($activate+'Compact') 2 'BLOCKED'} finally {$lease.Dispose()}
    Check ($activate+'Compact'+'-SimulateFailure') 2 'Synthetic pre-publication'
    [IO.File]::Copy("$fp/pair.json","$small/extra")
    Check ($activate+'Compact') 2 'Mixed'
    [IO.File]::Delete("$small/extra")
    foreach ($file in 'pair.json','index.bin','vocab.txt') {
        $path="$small/$file"
        $saved=[IO.File]::ReadAllBytes($path)
        if ($file -eq 'vocab.txt') {
            $bad=$saved.Clone()
            $bad[0]=$bad[0] -bxor 1
            [IO.File]::WriteAllBytes($path,$bad)
        } else {[IO.File]::Copy("$fp/$file",$path,$true)}
        Check ($activate+'Compact') 2 'manifest drift|Incompatible index|Wrong digest'
        [IO.File]::WriteAllBytes($path,$saved)
    }
    if ((Get-FileHash -LiteralPath "$root/current").Hash -cne $original) {throw 'Failed switch changed pointer'}
    Check @() 0 'active=fp32-'
    Check ($activate+'Compact') 0 'active=compact-.*previous=fp32-'
    Check $back 0 'active=fp32-.*previous=compact-'
    Check @() 0 'active=fp32-'
    Write-Output 'PASS: immutable pairs, lock, drift, mixed files, injected failure and rollback across processes'
    Documents @('-Action','Revoke','-Id','Z-copy')
    Check @() 2 'Obsolete catalog'
    Check $back 2 'Obsolete catalog'
    Check ($stage+'Compact') 2 'obsolete catalog'
    Documents @('-Action','Build','-Model','Compact')
    Check ($stage+'Compact') 0 'staged=compact-'
    Check ($activate+'Compact') 0 'active=compact-'
    Check $back 2 'Obsolete catalog'
    Check @() 0 'active=compact-'
    Write-Output 'PASS: revocation blocked stale reads and rollback even after rebuilding the active pair'
} finally {
    foreach ($path in $root,$docs) {
        if (Test-Path -LiteralPath $path) {Remove-Item -LiteralPath $path -Recurse -Force}
    }
}
