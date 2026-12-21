#Requires -Version 7.0
param([switch]$Apply,[switch]$RunLocal)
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
    if ('Search' -in $Arguments) {
        if ($Code -and ($lines -join "`n") -match 'model=|method=|score=|abstain') {throw 'Blocked search emitted results'}
        if (!$Code) {$lines | Where-Object {$_ -match '^model=|^Birch-00 .*score='}}
    }
}
function Documents([string[]]$Arguments) {
    & pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/../document-search/run.ps1" -RunLocal -Store $name @Arguments
    if ($LASTEXITCODE) {throw 'Fixture build failed'}
}
Check @() 0 'active=none'
Check @('-Action','Stage','-Model','FP32') 2 'require -Apply'
Check @('-Action','Rollback') 2 'require -Apply'
Check @('-Apply') 2 'read-only'
Check @('-Action','Search') 2 'requires -RunLocal'
Check @('-Action','Search','-Apply') 2 'read-only'
Check @('-Action','Search','-RunLocal','-Model','FP32') 2 'Specify -Model only'
Check @('-RunLocal') 2 'omit it for other actions'
if ((Test-Path -LiteralPath $root) -or (Test-Path -LiteralPath $docs)) {throw 'Read-only check wrote state'}
Write-Output 'PASS: empty status and opt-in controls'
if (!$Apply -and !$RunLocal) {return}
if (!$Apply -or !$RunLocal) {throw 'Disposable builds and searches require both -Apply and -RunLocal'}
if (!$IsWindows) {throw 'Disposable document builds require Windows x64'}
$stage=@('-Action','Stage','-Apply','-Model')
$activate=@('-Action','Activate','-Apply','-Model')
$back=@('-Action','Rollback','-Apply')
$search=@('-Action','Search','-Probe','1','-RunLocal')
function Search-Active($Expected) {
    # Make any attempt to read or replace the working index fail on Windows.
    $held=[IO.File]::Open("$docs/index.bin",'Open','Read','None')
    try {Check $search 0 "(?s)model=$Expected documents=120 chunks=240 .*method=hybrid .*Birch-00 rev=1 part=0 score="}
    finally {$held.Dispose()}
}
try {
    Documents @('-Action','Init','-Model','FP32')
    Check ($stage+'Compact') 2 'Incompatible index'
    Check ($stage+'FP32') 0 'staged=fp32-'
    Check $search 2 'No active pair'
    Check ($stage+'FP32') 2 'Immutable'
    Check @('-Action','Validate','-Model','FP32') 0 'validated=fp32-'
    Check ($activate+'FP32') 0 'active=fp32-'
    Check $back 2 'No previous'
    Documents @('-Action','Build','-Model','Compact')
    Check ($stage+'Compact') 0 'active=fp32-'
    Search-Active 'fp32'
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
    Search-Active 'compact'
    Check $back 0 'active=fp32-.*previous=compact-'
    Search-Active 'fp32'
    if ((Get-FileHash -LiteralPath "$small/index.bin").Hash -cne (Get-FileHash -LiteralPath "$docs/index.bin").Hash) {throw 'Working index changed'}
    Write-Output 'PASS: active FP32, Compact and rolled-back FP32 scored while working Compact index was inaccessible'
    Check @() 0 'active=fp32-'
    Write-Output 'PASS: immutable pairs, lock, drift, mixed files, injected failure and rollback across processes'
    Documents @('-Action','Revoke','-Id','Z-copy')
    Check $search 2 'Obsolete catalog'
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
