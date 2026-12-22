#Requires -Version 7.0
# Standalone entry copied into each generated project. No checkout dependency.
$ErrorActionPreference='Stop'
if (!$args.Count -or ($args.Count -eq 1 -and $args[0] -in 'help','--help')) {
    './winai build [--feed PATH] --apply    Build the local starter (feed required for WinUI)'
    './winai test --apply                   Run the starter test script'
    './winai run --run-local [--smoke]      Run this trusted project'
    'To edit or enable optional models, read README.md. Review scripts before granting execution.'
    exit 0
}
if ($args.Count -eq 1 -and $args[0] -eq '--version') { 'winai starter 0.89.0-preview.1'; exit 0 }
$command=$args[0]
if ($command -notin 'build','test','run') { 'Unknown command. See ./winai help.'; exit 2 }
$grant=if ($command -eq 'run') { '--run-local' } else { '--apply' }
$approved=$false
$smoke=$false
$feed=$null
for ($i=1;$i -lt $args.Count;$i++) {
    $token=$args[$i]
    if ($token -eq $grant -and !$approved) { $approved=$true }
    elseif ($command -eq 'run' -and $token -eq '--smoke' -and !$smoke) { $smoke=$true }
    elseif ($command -eq 'build' -and $token -eq '--feed' -and !$feed -and ++$i -lt $args.Count -and $args[$i] -notmatch '^\s*(-|$)') {
        $feed=$args[$i]
    } else { 'Invalid or duplicate option. See ./winai help.'; exit 2 }
}
if ($command -eq 'build') {
    $framework=(Get-Content -Raw -LiteralPath "$PSScriptRoot/winai-project.json" | ConvertFrom-Json).framework
    if ($feed -and $framework -ne 'winui') { 'Only WinUI takes --feed.'; exit 2 }
    if ($approved -and !$feed -and $framework -eq 'winui') { 'WinUI build requires --feed PATH.'; exit 2 }
}
if (!$approved) { "Dry run: review $command.ps1 first. Pass $grant to proceed."; exit 0 }
$forward=@()
if ($feed) { $forward=@('-Feed',$feed) }
if ($smoke) { $forward=@('-Smoke') }
& "$PSHOME/pwsh" -NoProfile -File "$PSScriptRoot/$command.ps1" @forward
exit $LASTEXITCODE
