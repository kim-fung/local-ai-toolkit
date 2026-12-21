#Requires -Version 7.0
# Read repository text only. Snapshot supplies a complete virtual checkout for tests.
param([System.Collections.IDictionary]$Snapshot)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot
$guides = 'plugins/windows-local-ai/skills/windows-local-ai/references'
$contracts = Get-Content -LiteralPath "$PSScriptRoot/sdk-contracts.json" -Raw | ConvertFrom-Json
$issues = [Collections.Generic.List[string]]::new()

function Require-Text($section, [string]$text, [string]$expected, $count = 1) {
    $found = [regex]::Matches($text, [regex]::Escape($expected)).Count
    if (!$expected.Trim() -or $found -ne $count) {
        $issues.Add("${path}: $section expected $count occurrence(s) of '$expected'; found $found")
    }
}

foreach ($name in 'foundry-local.md','windows-ml.md','windows-ai-apis.md','tools/test-windows-bindings.ps1','docs/binding-checks.md') {
    $guide = !$name.Contains('/')
    $path = if ($guide) { "$guides/$name" } else { $name }
    $contract = $contracts.$name
    $text = if ($null -ne $Snapshot) { $Snapshot[$path] } else { Get-Content -LiteralPath "$root/$path" -Raw }
    if (!$text) { throw "${path}: missing or empty SDK contract input" }
    $text = $text -replace '\r\n?', "`n"
    if ($guide) {
        # Keep claims outside examples; don't let a call in another fence satisfy a missing member.
        $text = $text -replace '(?s)<!--.*?-->', ''
        $pattern = '(?ms)^```csharp[ \t]*\n(.+?)^```[ \t]*$'
        $blocks = [regex]::Matches($text, $pattern)
        $examples = @($contract.examples.psobject.Properties)
        if (!$examples.Count -or $blocks.Count -ne $examples.Count) {
            $issues.Add("${path}: expected $($examples.Count) C# examples; found $($blocks.Count)")
        }
        for ($i = 0; $i -lt [Math]::Min($blocks.Count, $examples.Count); $i++) {
            $code = $blocks[$i].Groups[1].Value -replace '(?s)/\*.*?\*/|//[^\n]*',' ' -replace '\s+', ' '
            $example = $examples[$i]
            if (!$example.Value.Count) { throw "${path}: empty example contract" }
            foreach ($call in $example.Value) { Require-Text $example.Name $code $call }
        }
        $text = $text -creplace $pattern, ''
    }
    $text = $text -replace '\s+', ' '
    if (!$contract.evidence.Count) { throw "${path}: empty evidence contract" }
    foreach ($claim in $contract.evidence) { Require-Text 'evidence' $text $claim }
    if (!$guide) { continue }
    $sources = @($contract.sources.psobject.Properties)
    if (!$sources.Count -or !$contract.inline.Count) { throw "${path}: incomplete guide contract" }
    foreach ($source in $sources) {
        Require-Text 'source' $text "[$($source.Name)]($($source.Value))"
    }
    foreach ($entry in $contract.inline) {
        if ($entry -is [string]) { Require-Text 'inline' $text ('`' + $entry + '`') }
        else { Require-Text 'inline' $text ('`' + $entry.member + '`') $entry.count }
    }
}
if ($issues.Count) { throw ("SDK contract drift:`n" + ($issues -join "`n")) }
'Checked three SDK guides and cached binding evidence offline. No compilation, upstream or runtime verification.'
