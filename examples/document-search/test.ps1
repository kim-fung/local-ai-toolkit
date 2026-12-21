#Requires -Version 7.0
param([switch]$RunLocal,[switch]$BothModels)
$ErrorActionPreference='Stop'
if (!$RunLocal) { Write-Output 'BLOCKED: opt-in required (-RunLocal)'; exit 2 }
. "$PSScriptRoot/../pretrained/assets.ps1"
$name=[guid]::NewGuid().ToString('N')
$root=Resolve-AssetRoot "$env:TEMP/windows-local-ai/documents-$name"
if (Test-Path -LiteralPath $root) {throw 'Test store already exists'}
function Check([string[]]$Arguments,[int]$Code,[string]$Pattern) {
    $lines=& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -Store $name @Arguments 2>&1
    if ($LASTEXITCODE -ne $Code -or ($lines -join "`n") -notmatch $Pattern) {throw "Unexpected exit $LASTEXITCODE or output: $lines"}
}
Check @('-Action','Init') 2 'opt-in required'
Check @('-RunLocal') 0 'PASS: fixtures'
$model=if ($BothModels) {'FP32'} else {'Lexical'}
try {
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
    Check @('-RunLocal','-Action','Build','-Model',$model) 0 'documents=118 chunks=236'
    Check @('-RunLocal','-Action','Rollback') 0 'model=lexical documents=118'
    Check @('-RunLocal','-Action','Search','-Probe','61') 0 'abstain'
    Write-Output 'PASS: persistent CLI lifecycle and opt-in'
} finally {
    if (Test-Path -LiteralPath $root) {Remove-Item -LiteralPath $root -Recurse -Force}
}
