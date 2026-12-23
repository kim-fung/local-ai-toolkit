#Requires -Version 7.0
# Snapshot supplies a complete virtual checkout for isolated regression tests.
param([System.Collections.IDictionary]$Snapshot, [ValidateRange(1,3650)][int]$MaxAgeDays = 90)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$targets = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$anchors = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$links = [Collections.Generic.List[object]]::new()
$claims = @{}
$issues = [Collections.Generic.List[string]]::new()

function Get-HeadingSlug($heading) {
    $text = foreach ($part in [Markdig.Syntax.MarkdownObjectExtensions]::Descendants($heading.Inline)) {
        switch ($part.GetType().Name) {
            LiteralInline { $part.Content.ToString() }
            CodeInline { $part.Content }
            HtmlEntityInline { $part.Transcoded.ToString() }
        }
    }
    # GitHub keeps repeated spaces as separate hyphens.
    return (($text -join '').Trim().ToLowerInvariant() -replace '[^\p{L}\p{M}\p{N}_ -]','').Replace(' ','-')
}

function Check-SdkClaims($file, $document) {
    $prose = ($document.Html -replace '(?s)<pre\b.*?</pre>|<code\b.*?</code>','' -replace '<[^>]+>','')
    $versions = [regex]::Matches($prose,'Windows App SDK (\d+\.\d+\.\d+) stable\b')
    if (!$versions.Count) { return }
    $stamp = if ($prose -match '(?i)\b(?:Reviewed|Checked|Documentation snapshot:) (\d{4}-\d{2}-\d{2})\b') { $Matches[1] } else { 'undated' }
    foreach ($version in $versions) {
        $key = $version.Groups[1].Value
        $claims[$key] += @("$file ($stamp)")
    }
    if ($stamp -eq 'undated') {
        Write-Warning "Undated stable SDK claim: $file"
        return
    }
    try { $date = [datetime]::ParseExact($stamp,'yyyy-MM-dd',[cultureinfo]::InvariantCulture) }
    catch { Write-Warning "Invalid SDK date: $file ($stamp)"; return }
    $age = ([datetime]::UtcNow.Date - $date).Days
    if ($age -lt 0 -or $age -gt $MaxAgeDays) { Write-Warning "Review SDK date: $file ($stamp, $age days)" }
}

if ($null -eq $Snapshot) {
    $files = git -C $root -c core.quotePath=false ls-files --cached
    if ($LASTEXITCODE) { throw 'Cannot enumerate tracked files' }
} else { $files = $Snapshot.Keys }
[void]$targets.Add('.')
foreach ($file in $files) {
    $path = Join-Path $root $file
    if ($null -eq $Snapshot -and !(Test-Path -LiteralPath $path -PathType Leaf)) {
        if ($file -match '\.md$') { $issues.Add("Missing tracked document: $file") }
        continue
    }
    [void]$targets.Add($file)
    $dir = $file
    while ($dir.Contains('/')) {
        $dir = $dir.Substring(0,$dir.LastIndexOf('/'))
        if (!$targets.Add($dir)) { break }
    }
    if ($file -notmatch '\.md$') { continue }
    $source = if ($null -eq $Snapshot) { [IO.File]::ReadAllText($path) } else { $Snapshot[$file] }
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $anchors[$file] = $ids
    if (!$source) { continue }
    $doc = ConvertFrom-Markdown -InputObject $source
    Check-SdkClaims $file $doc
    foreach ($node in [Markdig.Syntax.MarkdownObjectExtensions]::Descendants($doc.Tokens)) {
        if ($node -is [Markdig.Syntax.HeadingBlock]) {
            $slug = Get-HeadingSlug $node
            $id = $slug
            $suffix = 0
            while (!$ids.Add($id)) {
                $suffix++
                $id = "$slug-$suffix"
            }
        } elseif ($node -is [Markdig.Syntax.Inlines.LinkInline] -and
            $node.Url -and $node.Url -notmatch '^(?:[a-z][a-z0-9+.-]*:|//)') {
            $links.Add([pscustomobject]@{ File=$file; Line=$node.Line+1; Url=$node.Url })
        }
    }
}
if ($claims.Count -gt 1) {
    $details = foreach ($key in $claims.Keys) { "$key in $($claims[$key] -join ', ')" }
    Write-Warning "Conflicting stable SDK versions: $($details -join '; ')"
}

foreach ($link in $links) {
    $location = "$($link.File):$($link.Line)"
    $url, $fragment = $link.Url -split '#',2
    $relative = [uri]::UnescapeDataString(($url -split '\?',2)[0])
    $target = $link.File
    if ($relative) {
        $base = [IO.Path]::GetDirectoryName((Join-Path $root $link.File))
        if ($relative.StartsWith('/')) { $base = $root; $relative = $relative.TrimStart('/') }
        $full = [IO.Path]::GetFullPath($relative,$base)
        $target = [IO.Path]::GetRelativePath($root,$full).Replace('\','/').TrimEnd('/')
    }
    if (!$targets.Contains($target)) { $issues.Add("${location}: missing target $($link.Url)") }
    elseif ($fragment -and $anchors.ContainsKey($target) -and
        !$anchors[$target].Contains([uri]::UnescapeDataString($fragment))) {
        $issues.Add("${location}: missing heading $($link.Url)")
    }
}
$index = 'examples/README.md'
if ($targets.Contains($index)) {
    $listed = @($links | Where-Object { $_.File -ceq $index -and $_.Url -cmatch '^[^./][^/]*/README\.md$' } | ForEach-Object { $_.Url.Split('/')[0] })
    foreach ($target in $targets) {
        if ($target -cmatch '^examples/([^/]+)$' -and $target -notmatch '\.[a-z0-9]+$' -and @($listed -ceq $Matches[1]).Count -ne 1) {
            $issues.Add("${index}: link $($Matches[1])/README.md exactly once")
        }
    }
}
if ($issues.Count) { throw ($issues -join "`n") }
"Checked $($links.Count) local Markdown links offline."
