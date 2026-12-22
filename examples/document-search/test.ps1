#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal,[switch]$BothModels)
$ErrorActionPreference='Stop'
if (!$RunLocal) { Write-Output 'BLOCKED: opt-in required (-RunLocal)'; exit 2 }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/storage.ps1"
$base=Get-DocumentBase
$name=[guid]::NewGuid().ToString('N')
$root=Resolve-AssetRoot "$base/documents-$name"
if (Test-Path -LiteralPath $root) {throw 'Test store already exists'}
function Check([string[]]$Arguments,[int]$Code,[string]$Pattern) {
    $lines=& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -Store $name @Arguments 2>&1
    if ($LASTEXITCODE -ne $Code -or ($lines -join "`n") -notmatch $Pattern) {throw "Unexpected exit $LASTEXITCODE or output: $lines"}
}
Check @('-Preview') 0 '(?s)\A(?!.*-Task ).*Lexical needs no model files'
foreach ($model in 'FP32','Compact') {
    $task=if ($model -eq 'FP32') {'Retrieval'} else {'Compact'}
    $hint='(?s)\A(?!.*-Task Compare).*\$env:TEMP/windows-local-ai/models.*artifact-doctor/run.ps1 -Task '+$task+' -RunLocal'
    Check @('-Preview','-Model',$model) 0 $hint
    Check @('-Action','Evaluate','-Model',$model) 2 $hint
}
Check @('-Preview','-RunLocal') 2 'omit -RunLocal'
Check @('-Action','Init') 2 'opt-in required.*\$env:TEMP/windows-local-ai/models'
Check @('-RunLocal','-Action','Evaluate','-Threshold','0.6') 2 'Search only'
foreach ($bad in 'NaN','Infinity','1.01','0,3','-0.1') {
    Check @('-RunLocal','-Action','Search','-Threshold',$bad) 2 'decimal threshold'
}
Check @('-RunLocal') 0 'PASS: fixtures'
$model=if ($BothModels) {'FP32'} else {'Lexical'}
try {
    $previousProfile=$env:USERPROFILE
    try {
        $env:USERPROFILE="$base/absent-cache-$name"
        Check @('-RunLocal','-Action','Init') 2 'runtime DLL missing'
        if (Test-Path -LiteralPath $root) {throw 'Failed Init published a store'}
    } finally { $env:USERPROFILE=$previousProfile }
    Check @('-RunLocal','-Action','Init','-Model',$model) 0 'documents=120 chunks=240'
    Check @('-RunLocal','-Action','Init') 2 'store exists'
    Check @('-RunLocal','-Action','Search','-Model',$model,'-Probe','1') 0 'short term pass'
    if ($BothModels) {
        Check @('-RunLocal','-Action','Search','-Model','Compact') 2 'compatible index'
    }
    Check @('-RunLocal','-Action','Update','-Id','Cedar-01') 0 'catalog committed'
    Check @('-RunLocal','-Action','Search','-Model',$model) 2 'compatible index'
    Check @('-RunLocal','-Action','Delete','-Id','Pine-10') 0 'catalog committed'
    Check @('-RunLocal','-Action','Revoke','-Id','Z-copy') 0 'catalog committed'
    Check @('-RunLocal','-Action','Build','-Model',$model) 0 'reused=234 built=2'
    Check @('-RunLocal','-Action','Build','-Model',$model) 0 'reused=236 built=0'
    if ($BothModels) {
        Check @('-RunLocal','-Action','Build','-Model','Compact') 0 'reused=0 built=236'
        Check @('-RunLocal','-Action','Search','-Model','Compact','-Threshold','1') 0 'abstain'
    }
    Check @('-RunLocal','-Action','Rollback') 0 'model=lexical documents=118'
    Check @('-RunLocal','-Action','Search','-Probe','61','-Threshold','0') 0 'score='
    Check @('-RunLocal','-Action','Search','-Probe','61','-Threshold','0.85') 0 'threshold=0.85'
    Check @('-RunLocal','-Action','Search','-Probe','61') 0 'abstain'
    Check @('-RunLocal','-Action','Revoke','-Id','Maple-03') 0 'catalog committed'
    Check @('-RunLocal','-Action','Search','-Probe','61') 2 'compatible index'
    Check @('-RunLocal','-Action','Build') 0 'reused=234 built=0'
    Write-Output 'PASS: persistent CLI lifecycle and opt-in'
} finally {
    if (Test-Path -LiteralPath $root) {Remove-Item -LiteralPath $root -Recurse -Force}
}
