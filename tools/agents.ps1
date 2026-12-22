#Requires -Version 7.0
# Static reference only. Never resolve a host, profile or project path here.
[CmdletBinding(PositionalBinding=$false)]
param(
    [Parameter(Mandatory)][ValidateSet('list','check','resolve')][string]$Action,
    [ValidateNotNullOrEmpty()][string]$HostName
)

$routes = [ordered]@{
    Copilot = @{
        Surface='GitHub Copilot CLI'; Parent='.github/skills/'; Manager='Copilot'
        Evidence='Discovery observed on CLI 1.0.114-0 with collection 0.14'
        Check='Inspect /skills list and verify the selected folder, including guides.'
    }
    VSCode = @{
        Surface='VS Code Copilot'; Parent='.github/skills/'; Manager='Copilot'
        Check='Confirm the active harness reads workspace skills in Agent Customizations.'
    }
    VisualStudio = @{
        Surface='Visual Studio Copilot'; Parent='.github/skills/'; Manager='Copilot'
        Check='Requires Visual Studio 2026 18.5+, Copilot subscription and agent mode. Check activation in chat.'
    }
    OpenCode = @{
        Surface='OpenCode'; Parent='.opencode/skills/'; Manager='OpenCode'
        Evidence='Discovery observed on 2.6.6 with collection 0.14'
        Check='Confirm skill permissions and the actual reference path. Use a folder, not an executable plugin.'
    }
    Claude = @{
        Surface='Claude Code'; Parent='.claude/skills/'; Manager='Claude'
        Check='Inspect /skills. A plugin command may be namespaced unlike /windows-local-ai.'
    }
    Codex = @{
        Surface='Codex'; Parent='.agents/skills/'; Manager='Codex'
        Check='Check ancestor scopes and /skills before trying $windows-local-ai.'
    }
    Cursor = @{
        Surface='Cursor'; Parent='.cursor/skills/'
        Check='Confirm project skill support in your build. Do not convert the folder into a rule.'
    }
    Windsurf = @{
        Surface='Windsurf Cascade'; Parent='.windsurf/skills/'
        Check='Confirm workspace skill discovery in Cascade. A workflow is not a skill folder.'
    }
    Gemini = @{
        Surface='Gemini CLI'; Parent='.gemini/skills/'
        Check='Check workspace trust and skill enablement without relaxing policy.'
    }
}

if ($HostName -and !$routes.Contains($HostName)) { throw 'Unknown host. Choose a name from agents list.' }
if ($Action -eq 'resolve') {
    if (!$HostName) { throw 'A host name is required.' }
    return $routes[$HostName]
}
'Offline route guidance only. No host or project inspected. Activation untested for this revision.'
foreach ($name in $routes.Keys) {
    if ($HostName -and $HostName -ne $name) { continue }
    $route = $routes[$name]
    $mode = if ($route['Manager']) { "manager -HostName $($route.Manager)" } else { 'manual candidate only; confirm vendor path first' }
    "${name}: $($route.Surface) | $($route.Parent) | $mode"
    if ($Action -eq 'check') {
        $evidence = $route['Evidence'] ?? 'Untested host'
        "  $evidence. $($route.Check)"
        if ($route['Manager']) {
            "  Preview: ./winai agents install --project PATH --host-name $name"
        } else {
            '  Manual only: confirm the path, then copy one complete skill folder into an unused destination. No managed rollback.'
        }
    }
}
if ($Action -eq 'check') {
    'Use one complete skill folder per ID. File verification does not prove discovery or activation. See docs/host-routes.md.'
}
