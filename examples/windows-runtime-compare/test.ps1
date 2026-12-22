#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal, [string]$Directory)
$ErrorActionPreference = 'Stop'
$runner = "$PSScriptRoot/run.ps1"
$shell = (Get-Process -Id $PID).Path
foreach ($extra in @{},@{Directory='invalid:guard'}) {
    $message = & $runner @extra
    if ($LASTEXITCODE -ne 2 -or $message -notmatch 'opt-in required') { throw 'guard failed' }
}
'PASS: default and directory-only calls refused before staging'
if (!$RunLocal) { exit 0 }
$params = @('-NoProfile','-NonInteractive','-File',$runner,'-RunLocal')
if ($Directory) { $params += @('-Directory',$Directory) }
& $shell @params | Tee-Object -Variable report
if ($LASTEXITCODE) { exit $LASTEXITCODE }
foreach ($pattern in 'ORT 1.28.3 |','ORT 1.32.0 |','Compared 3000 logits','PASS: matched CPU comparison') {
    if (!($report -like "*$pattern*")) { throw "missing: $pattern" }
}
foreach ($pattern in 'rejected invalid graph','rejected future IR','rejected wrong channels','recovery:','warm n=15') {
    if (@($report -like "$pattern*").Count -ne 2) { throw "incomplete: $pattern" }
}
