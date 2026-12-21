#Requires -Version 7.0
# Word counts and UTF-8 bytes are reproducible proxies, not model-token measurements.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$skills = Join-Path (Split-Path $PSScriptRoot) "$PluginRoot/skills"
$limits = @{'windows-local-ai'=675;'windows-local-ai-verify'=700;'windows-local-ai-migrate'=700}
$issues = @()
foreach ($id in $SkillFiles.Keys) {
    $folder = Join-Path $skills $id
    $words = @{}
    foreach ($file in $SkillFiles[$id]) {
        if (!$file.EndsWith('.md')) {continue}
        $s = Get-Content -LiteralPath (Join-Path $folder $file) -Raw -Encoding utf8
        $words[$file] = ($s.Trim() -split '\s+').Count
        $budget = if ($file -ceq 'SKILL.md') { $limits[$id] } else { 1550 }
        if ($words[$file] -gt $budget) { $issues += "$id/$file $($words[$file]) > $budget" }
        if ($file -ceq 'SKILL.md') {
            "$id : $($words[$file]) entry words, $([Text.Encoding]::UTF8.GetByteCount($s)) bytes"
        }
    }
    $largest = ($words.GetEnumerator() | Where-Object Key -ne 'SKILL.md' | Measure-Object Value -Maximum).Maximum
    if ($words['SKILL.md'] + $largest -gt 2200) { $issues += "$id exceeds entry + largest guide limit" }
}
if ($issues) { throw ($issues -join '; ') }
'PASS: entry and guide budgets. Actual context depends on host and workflow.'
