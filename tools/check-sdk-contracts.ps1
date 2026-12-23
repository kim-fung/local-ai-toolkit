#Requires -Version 7.0
using namespace System.Management.Automation.Language
# Read repository text only. Snapshot supplies a complete virtual checkout for tests.
param([System.Collections.IDictionary]$Snapshot)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot
$guides = 'plugins/local-ai-toolkit/skills/local-ai-toolkit/references'
$contracts = Get-Content -LiteralPath "$PSScriptRoot/sdk-contracts.json" -Raw | ConvertFrom-Json
$issues = [Collections.Generic.List[string]]::new()

function Require-Text($section, [string]$text, [string]$expected, $count = 1, [switch]$CSharp) {
    $literal = [regex]::Escape($expected)
    if ($CSharp -and $expected -match '^\w') { $literal = '(?<![\w.@])' + $literal }
    if ($CSharp -and $expected -match '\w$') { $literal += '(?!\w)' }
    $found = [regex]::Matches($text, $literal).Count
    if (!$expected.Trim() -or $found -ne $count) {
        $issues.Add("${path}: $section expected $count occurrence(s) of '$expected'; found $found")
    }
}

function Check-Pins($text, $pins) {
    $errors = $null
    $ast = [Parser]::ParseInput($text, [ref]$null, [ref]$errors)
    if ($errors.Count) { throw "${path}: binding script syntax error: $($errors[0].Message)" }
    $assignments = $ast.FindAll({ param($node) $node -is [AssignmentStatementAst] }, $true)
    foreach ($pin in 'win','ml','ai') {
        # Count writes even inside nested blocks, including typed and scoped reassignment.
        $writes = @(foreach ($assignment in $assignments) {
            if ($assignment.Left.Find({
                param($node)
                $node -is [VariableExpressionAst] -and ($node.VariablePath.UserPath -split ':')[-1] -eq $pin
            }, $true)) { $assignment }
        })
        if ($writes.Count -ne 1 -or $writes[0].Parent -ne $ast.EndBlock -or
            $writes[0].Left -isnot [VariableExpressionAst] -or $writes[0].Left.VariablePath.UserPath -ne $pin -or
            $writes[0].Operator -ne 'Equals' -or $writes[0].Right -isnot [CommandExpressionAst] -or
            $writes[0].Right.Expression -isnot [StringConstantExpressionAst] -or
            $writes[0].Right.Expression.Value -cne $pins.$pin) {
            $issues.Add("${path}: pin `$$pin requires one top-level literal assignment to '$($pins.$pin)'; found $($writes.Count) assignment(s)")
        }
    }
}

foreach ($name in 'foundry-local.md','windows-ml.md','windows-ai-apis.md','tools/test-windows-bindings.ps1','docs/maintainers/binding-checks.md') {
    $guide = !$name.Contains('/')
    $path = if ($guide) { "$guides/$name" } else { $name }
    $contract = $contracts.$name
    $text = if ($null -ne $Snapshot) { $Snapshot[$path] } else { Get-Content -LiteralPath "$root/$path" -Raw }
    if (!$text) { throw "${path}: missing or empty SDK contract input" }
    $text = $text -replace '\r\n?', "`n"
    if ($name -eq 'tools/test-windows-bindings.ps1') { Check-Pins $text $contract.pins }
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
            foreach ($call in $example.Value) { Require-Text $example.Name $code $call -CSharp }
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
