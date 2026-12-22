#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([ValidateSet('Small','Medium','Hybrid')][string]$Model='Medium', [switch]$RunLocal)
$ErrorActionPreference='Stop'
function Block($reason) {
    @{model=$Model; status='blocked'; reason=$reason} | ConvertTo-Json -Compress
    exit 2
}
if (!$RunLocal) {Block 'opt-in required (-RunLocal)'}
try {
    $rows=@(& "$PSScriptRoot/stage.ps1" -Model $Model -RunLocal)
    if ($LASTEXITCODE -eq 3) {Block 'generation timeout'}
    if ($LASTEXITCODE -ne 0) {
        if ($rows.Count -eq 1 -and $rows[0] -like 'BLOCKED: *') {Block $rows[0].Substring(9)}
        Block 'compiler or runtime failure'
    }
    $cases=[ordered]@{}
    $passed=0
    foreach ($row in $rows) {
        if ($row -cnotmatch '^([a-z-]+):(pass|mismatch|forbidden|incomplete)$') {Block 'invalid result'}
        $cases.Add($Matches[1],$Matches[2])
        if ($Matches[2] -eq 'pass') {$passed++}
    }
    if ($cases.Count -ne 8) {Block 'partial run'}
    $status=if ($passed -eq 8) {'pass'} else {'quality_failure'}
    @{model=$Model; status=$status; passed=$passed; total=$cases.Count; cases=$cases} | ConvertTo-Json -Compress
    if ($passed -ne 8) {exit 1}
    exit 0
} catch {Block 'staging or execution error'}
