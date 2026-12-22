#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$Apply,[switch]$RunLocal)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../document-search/storage.ps1"
. "$PSScriptRoot/pack.ps1"
$name=[guid]::NewGuid().ToString('N')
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
Check @('-Preview') 0 '(?s)\$env:TEMP/windows-local-ai/models.*FP32: .*?-Task Retrieval -RunLocal.*Compact: .*?-Task Compact -RunLocal.*Both exports: .*?-Task Compare -RunLocal'
foreach ($model in 'FP32','Compact') {
    $task=if ($model -eq 'FP32') {'Retrieval'} else {'Compact'}
    $hint="(?s)\A(?!.*-Task Compare).*artifact-doctor/run.ps1 -Task $task -RunLocal"
    Check @('-Preview','-Action','Stage','-Model',$model) 0 $hint
    Check @('-Action','Stage','-Model',$model) 2 $hint
}
Check @('-Preview','-Apply') 2 'omit -Apply'
Check @('-Preview','-RunLocal') 2 'omit -Apply'
Check @('-Action','Stage','-Model','FP32') 2 'require -Apply'
Check @('-Action','Rollback') 2 'require -Apply'
Check @('-Apply') 2 'read-only'
Check @('-Action','Search') 2 'requires -RunLocal'
Check @('-Action','Search','-Apply') 2 'read-only'
Check @('-Action','Search','-RunLocal','-Model','FP32') 2 'Specify -Model only'
Check @('-RunLocal') 2 'omit it for other actions'
function Test-Binding {
    # No filesystem probes: substitute both inputs to the encoder contract.
    function Select-Assets($Task) { $Task }
    function Get-Encoder($Export,$Pins) { "$Export/$Pins" }
    $epoch='A'*64
    $id="fp32-$(Get-ContractHash 'fp32/Retrieval')-$epoch"
    if ((Get-RollbackBinding 'none' $epoch) -ne 'none' -or
        (Get-RollbackBinding $id $epoch) -ne 'current' -or
        (Get-RollbackBinding $id ('B'*64)) -ne 'stale' -or
        (Get-RollbackBinding ($id.Replace('fp32','compact')) $epoch) -ne 'stale') {throw 'Incorrect rollback binding'}
}
Test-Binding
Write-Output 'PASS: preview, opt-in controls and synthetic rollback bindings'
if (!$Apply -and !$RunLocal) {return}
if (!$Apply -or !$RunLocal) {throw 'Disposable builds and searches require both -Apply and -RunLocal'}
if (!$IsWindows) {throw 'Disposable document builds require Windows x64'}
$base=Get-DocumentBase
$root=Resolve-AssetRoot "$base/packs-$name"
$docs=Resolve-AssetRoot "$base/documents-$name"
if ((Test-Path -LiteralPath $root) -or (Test-Path -LiteralPath $docs)) {throw 'Test store exists'}
Check @() 0 'active=none staged=none rollbackBinding=none'
if ((Test-Path -LiteralPath $root) -or (Test-Path -LiteralPath $docs)) {throw 'Read-only check wrote state'}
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

# Change only the targeted JSON token so all unrelated float spellings stay canonical.
function Set-TestSnapshot($Path,$Text) {
    $bytes=[Text.Encoding]::UTF8.GetBytes($Text)
    $digest=[Security.Cryptography.SHA256]::HashData($bytes)
    [IO.File]::WriteAllBytes($Path,[byte[]]($digest+$bytes))
}
function Test-DamagedPair($Folder,$Fault,[string[]]$Operation) {
    $index="$Folder/index.bin"
    $manifest="$Folder/pair.json"
    $saved=Read-Snapshot $index
    $pointer=[IO.File]::ReadAllText("$root/current")
    $paired=Test-Path -LiteralPath $manifest
    if ($paired) {$pair=[IO.File]::ReadAllText($manifest)}
    $text=$saved.Text
    $expected='Store.Read rejected'
    switch ($Fault) {
        'row' {$bad=$text.Replace('Birch campus. Collect','Birch campus. Invalid')}
        'schema' {$bad=$text.Replace('"Schema":2','"Schema":1'); $expected='Incompatible index'}
        'contract' {$bad=$text.Replace('"Contract":"','"Contract":"0'); $expected='Incompatible index'}
        'corpus' {
            $catalog=Read-Snapshot "$docs/catalog.bin"
            $old=($catalog.Text | ConvertFrom-Json).Corpus
            $bad=$text.Replace($old,('0'*64))
        }
        default {
            $first=$text.IndexOf('"Vector":[')+'"Vector":['.Length
            $comma=$text.IndexOf(',',$first)
            $replacement=switch ($Fault) {
                'width' {''}
                'nonfinite' {'1e999,'}
                'norm' {'2,'}
                default {throw 'Unknown mutation'}
            }
            $bad=$text.Substring(0,$first)+$replacement+$text.Substring($comma+1)
        }
    }
    if ($bad -ceq $text) {throw "Missing mutation: $Fault"}
    try {
        if ($Fault -eq 'corpus') {
            # Both files agree with each other, yet disagree with the current fixture set.
            Set-TestSnapshot "$docs/catalog.bin" ($catalog.Text.Replace($old,('0'*64)))
        }
        Set-TestSnapshot $index $bad
        if ($paired) {
            $hash=(Read-Snapshot $index).Hash
            [IO.File]::WriteAllText($manifest,$pair.Replace($saved.Hash,$hash))
        }
        Check $Operation 2 $expected
        if ([IO.File]::ReadAllText("$root/current") -cne $pointer) {throw "Pointer changed after $Fault"}
        if (!$paired -and (Get-ChildItem -LiteralPath $root -Directory -Filter 'compact-*')) {throw 'Invalid stage published'}
    } finally {
        Set-TestSnapshot $index $saved.Text
        if ($paired) {[IO.File]::WriteAllText($manifest,$pair)}
        if ($Fault -eq 'corpus') {Set-TestSnapshot "$docs/catalog.bin" $catalog.Text}
    }
}
$priorTmp=$env:TMP
$alternate=Resolve-AssetRoot "$base/alternate-$name"
New-Item -ItemType Directory -Path $alternate | Out-Null
try {
    $env:TMP=$alternate
    Documents @('-Action','Init','-Model','FP32')
    Check ($stage+'Compact') 2 'Incompatible index'
    Check ($stage+'FP32') 0 'staged=fp32-'
    Check $search 2 'No active pair'
    Check ($stage+'FP32') 2 'Immutable'
    Check @('-Action','Validate','-Model','FP32') 0 'validated=fp32-'
    Check ($activate+'FP32') 0 'active=fp32-'
    Check $back 2 'No previous'
    Documents @('-Action','Build','-Model','Compact')
    foreach ($fault in 'row','corpus','schema','contract') {Test-DamagedPair $docs $fault ($stage+'Compact')}
    Check ($stage+'Compact') 0 'active=fp32-'
    Search-Active 'fp32'
    $fp=(Get-ChildItem -LiteralPath $root -Directory -Filter 'fp32-*').FullName
    $small=(Get-ChildItem -LiteralPath $root -Directory -Filter 'compact-*').FullName
    Test-DamagedPair $small 'width' @('-Action','Validate','-Model','Compact')
    foreach ($fault in 'nonfinite','norm','row') {Test-DamagedPair $small $fault ($activate+'Compact')}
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
    Check @() 0 'active=fp32-.*previous=none rollbackBinding=none'
    Check ($activate+'Compact') 0 'active=compact-.*previous=fp32-'
    Search-Active 'compact'
    Test-DamagedPair $fp 'width' $back
    Write-Output 'PASS: checksummed bad row, schema, contract, obsolete corpus, width, nonfinite and norm rejected before publication'
    Check $back 0 'active=fp32-.*previous=compact-'
    Search-Active 'fp32'
    if ((Get-FileHash -LiteralPath "$small/index.bin").Hash -cne (Get-FileHash -LiteralPath "$docs/index.bin").Hash) {throw 'Working index changed'}
    Write-Output 'PASS: active FP32, Compact and rolled-back FP32 scored while working Compact index was inaccessible'
    Check @() 0 'active=fp32-.*previous=compact-.*rollbackBinding=current rollbackValidation=unchecked'
    Write-Output 'PASS: immutable pairs, lock, drift, mixed files, injected failure and rollback across processes'
    Documents @('-Action','Revoke','-Id','Z-copy')
    Check $search 2 'Obsolete catalog'
    Check @() 2 'Obsolete catalog'
    Check $back 2 'Obsolete catalog'
    Check ($stage+'Compact') 2 'obsolete catalog'
    Documents @('-Action','Build','-Model','Compact')
    Check ($stage+'Compact') 0 'staged=compact-'
    Check ($activate+'Compact') 0 'active=compact-'
    $rebuilt=(Get-FileHash -LiteralPath "$root/current").Hash
    Check @() 0 'active=compact-.*previous=fp32-.*rollbackBinding=stale rollbackValidation=unchecked'
    Check $back 2 'Obsolete catalog'
    if ((Get-FileHash -LiteralPath "$root/current").Hash -cne $rebuilt) {throw 'Stale rollback changed pointer'}
    Check @() 0 'active=compact-.*previous=fp32-.*rollbackBinding=stale'
    if ((Test-Path -LiteralPath "$alternate/windows-local-ai") -or !(Test-Path -LiteralPath "$docs/catalog.bin")) {throw 'Split authority across TEMP and TMP'}
    Write-Output 'PASS: shared TEMP authority with separate disposable TMP'
    Write-Output 'PASS: revocation blocked stale reads and rollback even after rebuilding the active pair'
} finally {
    $env:TMP=$priorTmp
    foreach ($path in $root,$docs,$alternate) {
        if (Test-Path -LiteralPath $path) {Remove-Item -LiteralPath $path -Recurse -Force}
    }
}
