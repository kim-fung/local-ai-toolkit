#Requires -Version 7.0
# -App tests another copy of the app, such as an unzipped package.
param([switch]$RunLocal, [string]$App, [string]$FoundryModel, [string]$FoundryCache, [string]$Picture)
$ErrorActionPreference='Stop'
$dir=if ($App) { (Resolve-Path -LiteralPath $App).Path } else { Join-Path $PSScriptRoot 'bin/Release/net11.0-windows10.0.26100.0' }
$packaged=Test-Path -LiteralPath "$dir/packaged.txt"
if ($packaged -and ($RunLocal -or $Picture)) { throw 'A packaged copy has no model scripts. Use -FoundryModel instead.' }
$arguments=@('--smoke')
if ($RunLocal) { $arguments+='--local' }
if ($FoundryModel) { $arguments+='--foundry-model',$FoundryModel }
if ($FoundryCache) { $arguments+='--foundry-cache',"`"$((Resolve-Path -LiteralPath $FoundryCache).Path)`"" }
if ($Picture) { $arguments+='--picture',"`"$((Resolve-Path -LiteralPath $Picture).Path)`"" }
foreach ($old in 'picture-real.txt','failure.txt','models-run.txt','foundry-real.txt') { Remove-Item -LiteralPath "$dir/$old" -ErrorAction Ignore }
$start=[datetime]::UtcNow
$process=Start-Process "$dir/Explorer.exe" -ArgumentList $arguments -PassThru
$limit=120000 + $(if ($RunLocal) {480000}) + $(if ($FoundryModel) {900000}) + $(if ($Picture) {180000})
if (!$process.WaitForExit($limit)) {
    $process.Kill($true)
    throw 'Explorer smoke timed out'
}
if ($process.ExitCode -ne 0) {
    $reason=if (Test-Path -LiteralPath "$dir/failure.txt") { Get-Content -LiteralPath "$dir/failure.txt" -Raw } else { 'No failure.txt was written.' }
    throw "Explorer smoke failed ($($process.ExitCode)). $reason"
}
$pages=@('home','this-pc-empty','this-pc','this-pc-narrow','this-pc-real','own-picture','own-picture-narrow','own-picture-failed')
$pages+='foundry-empty','foundry-busy','foundry','foundry-narrow','foundry-cut-off','foundry-cancelled','foundry-confirm'
$pages+='storage-empty','storage-offline','storage-models','storage-confirm','storage-narrow','storage-downloading'
$pages+='my-models-empty','my-models','my-models-code','my-models-narrow','my-models-duplicates'
if ($packaged) { $pages+='packaged-models','packaged-chat' }
else {
    $pages+='knowledge','chat','vision','models','performance','settings','developer','developer-narrow'
    $pages+='playground','playground-narrow','storage','snippet','recovery','recovery-narrow'
    $pages+='performance-empty','performance-detail','performance-narrow'
    $pages+='performance-save','performance-confirm','performance-inventory'
    $pages+='home-narrow','vision-narrow','models-narrow','settings-narrow','knowledge-narrow','knowledge-confirm','chat-narrow','copy-denied'
    $pages+='command-denied','session-confirm','session-confirm-narrow'
}
$missing=@()
if ($RunLocal) {
    $models=Get-Content -LiteralPath "$dir/models-run.txt" | ConvertFrom-Csv -Delimiter '=' -Header Name,State
    $missing=@($models | Where-Object State -ne 'ran' | ForEach-Object Name | Sort-Object)
    if ('MobileNet' -notin $missing) { $pages+='classification' }
}
if ($Picture) { $pages+='picture-real' }
if ($FoundryModel) { $pages+='foundry-real','storage-real' }
foreach ($page in $pages) {
    $image=Get-Item -LiteralPath "$dir/$page.png"
    if ($image.LastWriteTimeUtc -lt $start -or $image.Length -lt 1024) { throw "Missing capture: $page" }
}
if ($packaged) { 'PASS: packaged copy with its own .NET. Model scripts are off, tools without a model work, and the newer pages passed with fakes.' }
else { 'PASS: thirteen WinUI pages at two sizes with synthetic inputs, clear confirmations, exports, recovery, worker cleanup, history and manual mode. Foundry Local, downloads and hardware failures used fakes.' }
'PASS: real hardware list from a child process, and real decoding of synthetic pictures.'
if ($RunLocal) {
    $ran=@($models | Where-Object State -eq 'ran' | ForEach-Object Name | Sort-Object)
    "RAN: $(if ($ran) { $ran -join ', ' } else { 'no local models' })"
    if ($missing) { "SKIPPED, NOT TESTED: $($missing -join ', '). Files are not on this PC." }
}
if ($FoundryModel) {
    "PASS: real Foundry Local summary, chat, cancel and catalog lookup with $FoundryModel. Read the answers:"
    Get-Content -LiteralPath "$dir/foundry-real.txt"
}
if ($Picture) {
    'PASS: MobileNet and ViT-GPT-2 ran on your picture. Read the answers:'
    Get-Content -LiteralPath "$dir/picture-real.txt"
}
