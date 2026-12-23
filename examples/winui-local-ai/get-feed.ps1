#Requires -Version 7.4
# Fetches the archives pinned in feed.csv from nuget.org. Preview unless -Download is given.
param([switch]$Download, [string]$Directory = "$PSScriptRoot/.local/feed")
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$plan = @(Import-Csv -LiteralPath "$PSScriptRoot/feed.csv")
$pending = foreach ($item in $plan) {
    if ($item.archive -cnotmatch '^(?<id>[a-z][a-z0-9.]*?)\.(?<version>[0-9]+\.[0-9.]+)\.nupkg$' -or $item.sha256 -notmatch '^[A-F0-9]{64}$') {
        throw "Unexpected manifest entry: $($item.archive)"
    }
    $url = "https://api.nuget.org/v3-flatcontainer/$($Matches.id)/$($Matches.version)/$($item.archive)"
    $path = Join-Path $Directory $item.archive
    if (Test-Path -LiteralPath $path) {
        if ((Get-FileHash -LiteralPath $path).Hash -cne $item.sha256) { throw "Existing file does not match, not overwritten: $($item.archive)" }
        continue
    }
    [pscustomobject]@{ archive=$item.archive; bytes=[long]$item.bytes; sha256=$item.sha256; terms=$item.terms; url=$url; path=$path }
}
if (!$pending) { "All $($plan.Count) archives are present and match."; exit 0 }
$total = [math]::Round(($pending | Measure-Object bytes -Sum).Sum / 1MB)
"$(@($pending).Count) of $($plan.Count) archives missing ($total MB) from api.nuget.org:"
$pending | ForEach-Object { "  $($_.archive)  license: $($_.terms)" }
if (!$Download) { 'Preview only. Review the licenses, then run again with -Download.'; exit 2 }
$null = New-Item -ItemType Directory -Force -Path $Directory
foreach ($item in $pending) {
    $partial = "$($item.path).partial"
    try {
        Invoke-WebRequest -Uri $item.url -OutFile $partial
        if ((Get-Item -LiteralPath $partial).Length -ne $item.bytes -or (Get-FileHash -LiteralPath $partial).Hash -cne $item.sha256) {
            throw "Download does not match the pin: $($item.archive)"
        }
        Move-Item -LiteralPath $partial -Destination $item.path
        "Verified $($item.archive)"
    } finally {
        if (Test-Path -LiteralPath $partial) { Remove-Item -LiteralPath $partial }
    }
}
"All $($plan.Count) archives are present and match. Next: pwsh -NoProfile -File build.ps1"
