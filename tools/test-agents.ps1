#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$helper = Join-Path $PSScriptRoot 'agents.ps1'
# The static lookup needs no commands at all, including dynamic invocations.
$ast = (Get-Command $helper).ScriptBlock.Ast
if ($ast.Find({param($node) $node -is [Management.Automation.Language.CommandAst]}, $true)) {
    throw 'Route lookup must not invoke commands.'
}
$list = & $helper -Action list
$all = & $helper -Action check
$expected = @{
    Copilot='.github/skills/ | manager -HostName Copilot'; VSCode='.github/skills/ | manager -HostName Copilot'
    VisualStudio='.github/skills/ | manager -HostName Copilot'; Claude='.claude/skills/ | manager -HostName Claude'
    Codex='.agents/skills/ | manager -HostName Codex'; OpenCode='.opencode/skills/ | manager -HostName OpenCode'
    Cursor='.cursor/skills/ | manual candidate'; Windsurf='.windsurf/skills/ | manual candidate'; Gemini='.gemini/skills/ | manual candidate'
}
if (@($list -match '^[a-z]+: ').Count -ne $expected.Count) { throw 'Unexpected host count' }
foreach ($name in $expected.Keys) {
    $row = @($list -match "^${name}: ")
    $detail = & $helper -Action check -HostName $name.ToLowerInvariant()
    $route = & $helper -Action resolve -HostName $name.ToLowerInvariant()
    if ($route['Manager']) {
        if ($expected[$name] -cne "$($route.Parent) | manager -HostName $($route.Manager)" -or
            !($detail -match "agents install --project PATH --host-name $name$")) { throw "Incorrect preview: $name" }
    } elseif (!($detail -match 'Manual only:') -or $detail -match 'agents install') { throw "Incorrect manual guidance: $name" }
    if ($row.Count -ne 1 -or !$row[0].Contains($expected[$name]) -or $row[0] -notin $detail -or
        @($detail -match '^[a-z]+: ').Count -ne 1 -or $detail[2] -notin $all) { throw "Incorrect route: $name" }
    $status = if ($name -in 'Copilot','OpenCode') { 'Discovery observed' } else { 'Untested host' }
    if ($detail[2] -notmatch $status -or !($detail -match 'Activation untested')) { throw "Incorrect evidence: $name" }
}
foreach ($bad in @(@{Action='install'}, @{Action='resolve'}, @{Action='resolve';HostName='VS*'}, @{Action='list';HostName='*'}, @{Action='check';HostName='../unknown'}, @{Action='check';Apply=$true})) {
    $rejected = $false
    try { & $helper @bad | Out-Null } catch { $rejected = $true }
    if (!$rejected) { throw 'Unexpected input accepted' }
}
'PASS: offline agent routes, evidence boundaries and invalid inputs.'
