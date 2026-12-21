#Requires -Version 7.0
# Local only: fail on missing review records or changed references. Never contact a URL.
param([switch]$RequireFresh, [ValidateRange(1,3650)][int]$MaxAgeDays = 90)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
$today = [datetime]::UtcNow.Date
$targets = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($id in $SkillFiles.Keys) {
    foreach ($file in $SkillFiles[$id]) {
        if (!$file.StartsWith('references/')) { continue }
        $name = "$id/$file"
        $text = Get-Content -LiteralPath (Join-Path $repo "$PluginRoot/skills/$name") -Raw
        # The first ISO date is the maintainer's review date, not a release timestamp.
        $raw = [regex]::Match($text, '\b20\d\d-\d\d-\d\d\b').Value
        $date = [datetime]::ParseExact($raw,'yyyy-MM-dd',[cultureinfo]::InvariantCulture)
        $age = ($today - $date).Days
        if ($age -lt 0) { throw "Future review date in $name" }
        if ($age -gt $MaxAgeDays) {
            if ($RequireFresh) { throw "Source review overdue: $name ($age days)" }
            Write-Warning "Source review due: $name ($age days)"
        }
        $links = [regex]::Matches($text,'\]\((https://[^)\s]+)\)')
        if (!$links.Count) { throw "No authoritative link in $name" }
        foreach ($link in $links) {
            $url = [uri]$link.Groups[1].Value
            if (!$url.IsAbsoluteUri -or !$url.Host -or $url.UserInfo) { throw "Invalid source in $name" }
            [void]$targets.Add($url.AbsoluteUri)
        }
        "{0} | reviewed {1} | {2} citations | {3} words" -f $name, $raw, $links.Count, ($text -split '\s+').Count
    }
}
"$($targets.Count) distinct source URLs. Check primary content separately before release."
