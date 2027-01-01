#Requires -Version 7.0
# -App tests another copy of the app, such as an unzipped package. -FoundryModel uses a real model by name. -OtherModel is compared with it.
param([string]$App, [string]$FoundryModel, [string]$OtherModel, [string]$FoundryCache, [switch]$Dark)
$ErrorActionPreference='Stop'
$dir=if ($App) { (Resolve-Path -LiteralPath $App).Path } else { Join-Path $PSScriptRoot 'bin/Release/app' }
$packaged=Test-Path -LiteralPath "$dir/packaged.txt"
$arguments=@('--smoke')
if ($Dark) { $arguments+='--dark' }
if ($FoundryModel) { $arguments+='--foundry-model',$FoundryModel }
if ($OtherModel) { if (!$FoundryModel) { throw 'Use -OtherModel with -FoundryModel.' }; $arguments+='--other-model',$OtherModel }
if ($FoundryCache) { $arguments+='--foundry-cache',"`"$((Resolve-Path -LiteralPath $FoundryCache).Path)`"" }
foreach ($old in 'failure.txt','foundry-real.txt') { Remove-Item -LiteralPath "$dir/$old" -ErrorAction Ignore }
$start=[datetime]::UtcNow
$process=Start-Process "$dir/Explorer.exe" -ArgumentList $arguments -PassThru
$limit=150000 + $(if ($FoundryModel) {900000})
if (!$process.WaitForExit($limit)) {
    $process.Kill($true)
    throw 'Explorer smoke timed out'
}
if ($process.ExitCode -ne 0) {
    $reason=if (Test-Path -LiteralPath "$dir/failure.txt") { Get-Content -LiteralPath "$dir/failure.txt" -Raw } else { 'No failure.txt was written.' }
    throw "Explorer smoke failed ($($process.ExitCode)). $reason"
}
$pages=@('home','home-narrow','home-found','privacy','privacy-narrow','this-pc-empty','this-pc','this-pc-narrow','this-pc-real')
$pages+='my-models-empty','my-models','my-models-narrow','use-in-my-app','use-in-my-app-code','use-in-my-app-narrow','my-models-duplicates'
$pages+='try-empty','try-busy','try','try-narrow','try-failed','ask-empty','ask','ask-narrow','try-ollama','try-choose-name','compare','compare-narrow','use-summary-code','use-summary-narrow','own-instruction','own-instruction-narrow','fields','fields-narrow','fields-one','use-fields-code'
$pages+='get-empty','get','get-narrow','get-confirm','get-downloading','clear-confirm','cleanup-warning'
if ($FoundryModel) { $pages+='foundry-real','own-instruction-real','fields-real','ask-real','get-real' }
if ($OtherModel) { $pages+='compare-real' }
foreach ($page in $pages) {
    $image=Get-Item -LiteralPath "$dir/$page.png"
    if ($image.LastWriteTimeUtc -lt $start -or $image.Length -lt 1024) { throw "Missing capture: $page" }
}
"PASS: every page at two sizes$(if ($packaged) {', in a packaged copy with its own .NET'}), with cancel, late results, failures, confirmations and clearing."
'PASS: Foundry Local, downloads and an Ollama or LM Studio server used fakes. The hardware list was real.'
if ($FoundryModel) {
    "PASS: real Foundry Local summary, questions, cancel and model list with $FoundryModel. Read the answers:"
    Get-Content -LiteralPath "$dir/foundry-real.txt"
}
