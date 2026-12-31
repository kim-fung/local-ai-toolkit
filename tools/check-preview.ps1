#Requires -Version 7.4
using namespace System.Management.Automation.Language
param([string]$ExpectedVersion, [string]$FixtureRoot)
$ErrorActionPreference = 'Stop'
# Only load the adjacent trusted helper, never scripts from a fixture.
. "$PSScriptRoot/collection.ps1"
$root = if ($FixtureRoot) { [IO.Path]::GetFullPath($FixtureRoot) } else { Split-Path $PSScriptRoot }
Assert-Collection $root
$version = (Read-Manifest $root "$PluginRoot/plugin.json").version
if ($ExpectedVersion -and $version -cne $ExpectedVersion) { throw "Expected $ExpectedVersion; plugin declares $version" }
$catalog = Read-Manifest $root 'models/catalog/catalog.json'
if ($catalog.version -isnot [string] -or $catalog.version -cne $version.Split('-')[0]) {
    throw "models/catalog/catalog.json: expected numeric version for $version"
}

function Check-Launcher($file, $prefix) {
    $errors = $null
    $ast = [Parser]::ParseInput([IO.File]::ReadAllText("$root/$file"), [ref]$null, [ref]$errors)
    if ($errors.Count) { throw "${file}: launcher parse error" }
    # Match a literal output statement in the version branch, not comments or help text.
    $outputs = @(foreach ($statement in $ast.FindAll({param($node) $node -is [IfStatementAst]}, $true)) {
        foreach ($clause in $statement.Clauses) {
            if ($clause.Item1.Extent.Text -cnotmatch '[''"]--version[''"]') { continue }
            $line = $clause.Item2.Statements[0]
            if ($line -is [PipelineAst] -and $line.PipelineElements.Count -eq 1 -and
                $line.PipelineElements[0] -is [CommandExpressionAst] -and
                $line.PipelineElements[0].Expression -is [StringConstantExpressionAst]) {
                $line.PipelineElements[0].Expression.Value
            }
        }
    })
    if ($outputs.Count -ne 1 -or $outputs[0] -cne "$prefix $version") { throw "${file}: expected static '$prefix $version'" }
}
Check-Launcher 'lait.ps1' 'lait'
Check-Launcher 'tools/project-entry.ps1' 'lait starter'
# Read the compiled launcher's version as data. Never evaluate the project.
foreach ($file in 'cli/lait.csproj','mcp/lait-mcp.csproj') {
    $project = [xml][IO.File]::ReadAllText("$root/$file")
    $declared = @($project.SelectNodes('//Version'))
    if ($declared.Count -ne 1 -or $declared[0].InnerText -cne $version) { throw "${file}: expected one Version of $version" }
}

$preview = '\b[0-9]+\.[0-9]+\.[0-9]+-(?:preview|beta)\.[0-9]+\b'
foreach ($file in 'README.md','SECURITY.md','CONTRIBUTING.md','docs/compatibility.md','docs/product-map.md','docs/install.md','docs/maintainers/preview-checks.md','site/index.html','docs/guide/index.html','CHANGELOG.md') {
    $text = [IO.File]::ReadAllText("$root/$file")
    if ($file -eq 'CHANGELOG.md') {
        $text = [regex]::Match($text, '(?m)^## [0-9][^\r\n]*').Value
    }
    $refs = [regex]::Matches($text, $preview)
    if (!$refs.Count -or @($refs | Where-Object { $_.Value -cne $version }).Count -or
        ($file -eq 'docs/install.md' -and (!$text.Contains("dist/$version/") -or !$text.Contains("-$version.zip")))) {
        throw "${file}: expected current preview $version"
    }
}

# Resolve only simple relative file URLs. Check spelling even on case-insensitive disks.
function Resolve-GuideFile($source, $relative) {
    if (!$relative) { return $source }
    if ($relative -match '^/|[:\\\x00-\x1f]') { throw "${source}: expected local relative link" }
    $base = [IO.Path]::GetDirectoryName("$root/$source")
    $target = [IO.Path]::GetRelativePath($root, [IO.Path]::GetFullPath($relative, $base)).Replace('\','/')
    if ($target -match '^\.\.(?:/|$)') { throw "${source}: link outside checkout" }
    $path = $root
    foreach ($part in $target.Split('/')) {
        $item = @(Get-ChildItem -LiteralPath $path -Force).Where({ $_.Name -ceq $part }, 'First')
        if (!$item.Count -or ($item[0].Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "${source}: missing, mis-cased or linked target $target"
        }
        $path = $item[0].FullName
    }
    if ($item[0].PSIsContainer) { throw "${source}: expected a file at $target" }
    $target
}

# Check the two README image forms used by this project. The Markdown link
# checker does not resolve raw HTML image attributes.
$readme = [IO.File]::ReadAllText("$root/README.md") -replace '(?s)<!--.*?-->',''
if (!$readme.Contains('<h1 align="center">Local AI Toolkit</h1>') -or
    !$readme.Contains('git clone https://github.com/kim-fung/local-ai-toolkit.git') -or
    $readme -cnotmatch '(?m)^cd local-ai-toolkit\r?$') {
    throw 'README.md: expected current product name and repository instructions'
}
if ($readme -cnotmatch '<img\s+[^>]*src="site/mark\.svg"' -or
    $readme -cnotmatch '!\[[^\]\r\n]+\]\(site/explorer\.png\)') {
    throw 'README.md: expected the local project mark and labeled Explorer capture'
}
foreach ($asset in 'site/mark.svg','site/explorer.png') { $null = Resolve-GuideFile 'README.md' $asset }

# The website links to this repository on GitHub, because only its own folder is
# published. Those links must still name a file here. The guide works offline.
$repository = 'https://github.com/kim-fung/local-ai-toolkit'
$readmeSections = @([regex]::Matches($readme, '(?m)^#{2,6} +(.+?)\s*$') | ForEach-Object {
    $_.Groups[1].Value.ToLowerInvariant() -replace '[^\w\- ]','' -replace ' ','-'
})
$pageIds = @{}
$links = [Collections.Generic.List[object]]::new()
foreach ($page in 'site/index.html','docs/guide/index.html') {
    $html = [IO.File]::ReadAllText("$root/$page") -replace '(?s)<!--.*?-->',''
    if (!$html.Contains('<title>Local AI Toolkit')) { throw "${page}: expected current product title" }
    $ids = $pageIds[$page] = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($tag in [regex]::Matches($html, '<[a-zA-Z][^>]*>')) {
        if ($tag.Value -match '^<base\b') { throw 'Unsupported guide base URL' }
        foreach ($attr in [regex]::Matches($tag.Value, '(?i)\s(id|href|src|srcset)\s*=\s*(?:"([^"]*)"|''([^'']*)''|([^\s>]+))')) {
            $value = [Net.WebUtility]::HtmlDecode($attr.Groups[2].Value + $attr.Groups[3].Value + $attr.Groups[4].Value)
            if ($attr.Groups[1].Value -eq 'id') {
                if (!$value -or !$ids.Add($value)) { throw "${page}: empty or duplicate id $value" }
            } elseif ($page -ceq 'site/index.html' -and $tag.Value -cmatch '^<a\s' -and $value.StartsWith("$repository#", [StringComparison]::Ordinal)) {
                if ($readmeSections -cnotcontains $value.Substring($repository.Length + 1)) { throw "${page}: missing README section $value" }
            } elseif ($page -ceq 'site/index.html' -and $tag.Value -cmatch '^<a\s' -and
                ($value -ceq $repository -or $value.StartsWith("$repository/blob/main/", [StringComparison]::Ordinal))) {
                if ($value -cne $repository) { $null = Resolve-GuideFile 'README.md' (($value.Substring("$repository/blob/main/".Length) -split '#',2)[0]) }
            } elseif ($value -cne 'data:,') { $links.Add(@{source=$page; url=$value}) }
        }
    }
}
$styles = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
for ($i = 0; $i -lt $links.Count; $i++) {
    $source = $links[$i].source
    $url = $links[$i].url.Trim()
    if (!$url) { throw "${source}: empty link" }
    $path, $fragment = $url -split '#',2
    $target = Resolve-GuideFile $source ([uri]::UnescapeDataString(($path -split '\?',2)[0]))
    if ($fragment -and (!$pageIds.ContainsKey($target) -or !$pageIds[$target].Contains([uri]::UnescapeDataString($fragment)))) {
        throw "${source}: missing or unsupported fragment $url"
    }
    if ($target.EndsWith('.css') -and $styles.Add($target)) {
        $css = [IO.File]::ReadAllText("$root/$target") -replace '(?s)/\*.*?\*/',''
        if ($css -match '@import\b') { throw "${target}: unsupported CSS import" }
        foreach ($ref in [regex]::Matches($css, '(?i)url\(\s*[''"]?([^''")]+)[''"]?\s*\)')) {
            $links.Add(@{source=$target; url=$ref.Groups[1].Value})
        }
    }
}
if (!$links.Count -or @($pageIds.Values | Where-Object Count -eq 0).Count) { throw 'Missing guide links or IDs' }
"Checked preview $version, collection, legal copies and $($links.Count) static guide links offline."
