#Requires -Version 7.4
param([switch]$CheckInventory, [switch]$CheckBindings, [switch]$SkipExamples,
      [switch]$CheckLoopback, [switch]$BuildDesktop, [switch]$BuildWinUI)

$ErrorActionPreference = 'Stop'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
$env:DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
$env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
$repo = Split-Path $PSScriptRoot
if ($SkipExamples -and ($CheckLoopback -or $BuildDesktop -or $BuildWinUI)) { throw 'Explicit example checks conflict with SkipExamples' }
if (($BuildDesktop -or $BuildWinUI) -and !$IsWindows) { throw 'Desktop examples require Windows' }
function Run-Check([string]$Label, [string]$Command, [string[]]$Arguments) {
    Write-Output "== $Label =="
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Label exited $LASTEXITCODE" }
}
function Run-Script([string]$Name, [string[]]$Extra = @()) {
    Run-Check $Name 'pwsh' (@('-NoProfile','-NonInteractive','-File',$Name) + $Extra)
}

Push-Location -LiteralPath $repo
try {
    Run-Script 'tools/check-source-tree.ps1'
    Run-Script 'tools/test-source-tree.ps1'
    Run-Script 'tools/check-preview.ps1'
    Run-Script 'tools/test-preview.ps1'
    if ($CheckInventory) { Run-Script 'tools/check-skill.ps1' @('-CheckInventory') }
    else { Run-Script 'tools/check-skill.ps1' }
    Run-Script 'tools/test-guidance.ps1'
    Run-Script 'tools/test-context.ps1'
    Run-Script 'tools/test-measure-samples.ps1'
    if ($PSVersionTable.PSVersion -ge [version]'7.4') {
        Run-Script 'examples/platform-qualification/test.ps1'
        Run-Script 'examples/platform-qualification/test-device.ps1'
    }
    Run-Script 'examples/windows-runtime-compare/test.ps1'
    if ($PSVersionTable.PSVersion -ge [version]'7.4') { Run-Script 'examples/runtime-lab/test.ps1' }
    Run-Script 'tools/test-cli.ps1'
    Run-Script 'tools/test-installed-models.ps1'
    Run-Script 'tools/test-agents.ps1'
    Run-Script 'tools/test-catalog.ps1'
    Run-Script 'tools/test-distribution.ps1'
    Run-Script 'tools/test-notice-inventory.ps1'
    if ($IsWindows) { Run-Script 'examples/winui-local-ai/test-feed.ps1' }
    Run-Script 'tools/test-starter.ps1'
    Run-Script 'tools/test-summary-check.ps1'
    Run-Script 'tools/test-vision-fixture.ps1'
    Run-Script 'tools/check-sources.ps1'
    Run-Script 'tools/check-sdk-contracts.ps1'
    Run-Script 'tools/test-sdk-contracts.ps1'
    if ($IsWindows) { Run-Script 'tools/test-project-manager.ps1' }
    else { Write-Output 'SKIPPED: Windows project manager checks.' }
    Run-Script 'tools/test-docs.ps1'
    Run-Script 'tools/check-docs.ps1'
    Run-Script 'examples/deployment-preflight/test.ps1'
    Run-Script 'examples/meeting-assistant/test.ps1' @('-ParserOnly')
    Run-Script 'examples/performance-lab/test.ps1'
    Run-Script 'examples/pretrained/test.ps1'
    Run-Script 'examples/pretrained/test-acquisition.ps1'
    Run-Script 'examples/artifact-doctor/test.ps1'
    Run-Script 'examples/inference-bench/test.ps1'
    Run-Script 'examples/model-lifecycle/test.ps1'
    Run-Script 'examples/cached-qwen/test.ps1'
    Run-Script 'examples/knowledge/test.ps1'
    Run-Script 'examples/generation-quality/test.ps1'
    Run-Script 'examples/retrieval-quality/test.ps1'
    if ($SkipExamples) { Write-Output 'SKIPPED: Node and .NET examples. SDK consumers, generated apps, integrations and adapter suites also skipped.' }
    else {
        Run-Script 'examples/private-notes/test.ps1'
        Run-Script 'src/test.ps1' @('-WithNode')
        Run-Script 'tools/test-local-server.ps1'
        Run-Script 'tools/test-sdk-consumers.ps1'
        Run-Script 'tools/test-generated.ps1'
        Run-Script 'tools/test-integration.ps1' @('-BuildFixtures')
        Run-Script 'tools/test-feature-adapters.ps1' @('-BuildFixtures')
        Run-Script 'tools/test-media-adapters.ps1' @('-BuildFixtures')
        Run-Script 'examples/node-semantic/test.ps1'
        Run-Script 'tools/test-semantic-directory.ps1'
        if ($IsWindows) {
            Run-Check 'Build local CLI for parity tests' 'dotnet' @('build','cli/lait.csproj','-c','Release','--disable-build-servers')
            Run-Script 'cli/test.ps1'
            Run-Script 'cli/test-package.ps1'
            Run-Check 'Build MCP server' 'dotnet' @('build','mcp/lait-mcp.csproj','-c','Release','--disable-build-servers')
            Run-Script 'mcp/test.ps1'
        }
        Run-Script 'examples/foundry-local-notes/tests/qualify-offline.ps1'
        if ($PSVersionTable.PSVersion -ge [version]'7.4') { Run-Script 'examples/larger-model/test.ps1' }
        if ($BuildWinUI) {
            Run-Script 'examples/winui-local-ai/build.ps1'
            Run-Script 'examples/local-ai-explorer/build.ps1'
            Run-Script 'examples/meeting-assistant/build.ps1'
            Run-Script 'examples/image-studio/build.ps1'
            Run-Script 'examples/knowledge-assistant/build.ps1'
        }
        Run-Check 'Recorded performance dashboard' 'node' @('examples/performance-dashboard/test.cjs')
        if ($CheckLoopback) { Run-Check 'Chat transport fixtures' 'node' @('--test','examples/chat-console/chat.test.mjs') }
        if ($IsWindows -and $PSVersionTable.PSVersion -ge [version]'7.5') { Run-Script 'examples/image-organizer/test.ps1' }
        else { Write-Output 'SKIPPED: Image Organizer requires Windows and PowerShell 7.5 or newer.' }
        if ($BuildDesktop) {
            Run-Check 'Knowledge Explorer' 'dotnet' @('build','examples/knowledge-explorer','-c','Release','--disable-build-servers')
            Run-Check 'Receipt Review offline restore' 'dotnet' @('restore','examples/receipt-review','--configfile','examples/receipt-review/NuGet.Config')
            Run-Check 'Receipt Review' 'dotnet' @('build','examples/receipt-review','--no-restore','--disable-build-servers')
        }
        Run-Check 'Local chat adapters' 'node' @('--test','examples/local-chat/chat.test.mjs')
        Run-Check 'Worker startup and disposal' 'node' @('--test','examples/worker-lifecycle/session.test.mjs')
        Run-Check 'Local caption boundary' 'node' @('--test','examples/electron-image-service/service.test.cjs','examples/electron-image-service/caption.test.cjs')
        Run-Check 'Local search index' 'node' @('examples/local-search/search.test.cjs')
        Run-Check 'Local association model' 'node' @('examples/local-search/semantic.test.cjs')
        if ($IsWindows) {
            Run-Script 'examples/windows-ai-operations/check.ps1'
            if ($CheckBindings) { Run-Script 'examples/windows-ai-operations/check.ps1' @('-Inspect') }
        } else { Write-Output 'SKIPPED: Windows-specific caption and text adapter checks.' }
        Run-Script 'examples/dotnet-local-pipeline/check.ps1'
        if ($CheckBindings) { Run-Script 'examples/desktop-ocr/check.ps1' @('-Inspect') }
        else { Run-Script 'examples/desktop-ocr/check.ps1' }
        Run-Check 'Synthetic note lifecycle' 'dotnet' @('run','--project','examples/foundry-local-notes/tests','--configuration','Release')
    }
    if ($CheckBindings) {
        if ($IsWindows) { Run-Script 'examples/local-caption/test.ps1' }
        Run-Script 'tools/test-windows-bindings.ps1' @('-Inspect')
    }
    Run-Script 'tools/test-packages.ps1'
    if ($IsWindows) { Run-Script 'tools/test-archive-adoption.ps1' }
    else { Write-Output 'SKIPPED: Windows standalone archive installation rehearsal.' }
    Write-Output 'Offline checks passed. Live hosts, models and deployment require separate testing.'
} finally { Pop-Location }
