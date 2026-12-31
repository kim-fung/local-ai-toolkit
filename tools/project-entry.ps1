#Requires -Version 7.0
# Standalone entry copied into each generated project. No checkout dependency.
$ErrorActionPreference='Stop'
if (!$args.Count -or ($args.Count -eq 1 -and $args[0] -in 'help','--help')) {
    './lait build [--feed PATH] --apply    Build the local starter (feed required for WinUI, optional for Foundry)'
    './lait test --apply                   Run the starter test script'
    './lait run --run-local [--smoke]      Run this trusted project'
    'To edit or enable optional models, read README.md. Review scripts before granting execution.'
    exit 0
}
if ($args.Count -eq 1 -and $args[0] -eq '--version') { 'lait starter 1.0.0-beta.6'; exit 0 }
$command=$args[0]
if ($command -notin 'build','test','run') { 'Unknown command. See ./lait help.'; exit 2 }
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
    } else { 'Invalid or duplicate option. See ./lait help.'; exit 2 }
}
$marker=Get-Item -Force -LiteralPath "$PSScriptRoot/lait-project.json" -ErrorAction SilentlyContinue
if (!$marker -or $marker.PSIsContainer -or $marker.LinkType -or $marker.Length -gt 2048 -or ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint)) { 'Missing or invalid lait-project.json.'; exit 1 }
$meta=Get-Content -Raw -LiteralPath $marker.FullName | ConvertFrom-Json
$framework=$meta.framework
if ($meta.format -isnot [string] -or $meta.format -cne 'lait-1' -or $framework -isnot [string] -or $framework -cnotin 'winui','dotnet','electron','foundry','server') { 'Unknown starter type.'; exit 1 }
if ($command -eq 'build') {
    if ($feed -and $framework -cnotin 'winui','foundry') { 'Only WinUI and Foundry take --feed.'; exit 2 }
    if ($approved -and !$feed -and $framework -eq 'winui') { 'WinUI build requires --feed PATH.'; exit 2 }
}
if (!$approved) { "Dry run: review $command.ps1 first. Pass $grant to proceed."; exit 0 }
$forward=@()
if ($feed) { $forward=@('-Feed',$feed) }
if ($smoke) { $forward=@('-Smoke') }
& "$PSHOME/pwsh" -NoProfile -File "$PSScriptRoot/$command.ps1" @forward
exit $LASTEXITCODE
