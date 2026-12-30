#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$repo = Split-Path $PSScriptRoot
$check = "$PSScriptRoot/check-preview.ps1"
$fixture = Join-Path ([IO.Path]::GetTempPath()) "preview test $([guid]::NewGuid())"
$version = (Read-Manifest $repo "$PluginRoot/plugin.json").version
$other = '99.98.97-preview.6'

function Write-Fixture($file, $text) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$fixture/$file"))
    [IO.File]::WriteAllText("$fixture/$file", $text)
}

function Expect-Rejection($file, $before, $after, $reason) {
    $original = [IO.File]::ReadAllText("$fixture/$file")
    $changed = $original.Replace($before, $after)
    if ($changed -ceq $original) { throw "Mutation did not apply: $file" }
    try {
        Write-Fixture $file $changed
        $null = & $check -FixtureRoot $fixture
    } catch {
        if (!$_.Exception.Message.Contains($reason)) { throw }
        return
    } finally { Write-Fixture $file $original }
    throw "Missed mutation: $file ($reason)"
}

try {
    foreach ($file in $CatalogPayload) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$fixture/$file"))
        [IO.File]::Copy("$repo/$file", "$fixture/$file")
    }
    foreach ($file in 'SECURITY.md','CONTRIBUTING.md','docs/product-map.md','docs/compatibility.md') {
        Write-Fixture $file $version
    }
    Write-Fixture 'docs/install.md' "dist/$version/plugin-$version.zip"
    Write-Fixture 'docs/maintainers/preview-checks.md' "-ExpectedVersion $version"
    Write-Fixture 'CHANGELOG.md' "## $version`n## $other"
    Write-Fixture 'models/catalog/catalog.json' ('{"version":"' + $version.Split('-')[0] + '"}')
    foreach ($file in 'lait.ps1','tools/project-entry.ps1') {
        $prefix = if ($file -eq 'lait.ps1') { 'lait' } else { 'lait starter' }
        Write-Fixture $file "throw 'Must not run'`nif (`$args[0] -eq '--version') { '$prefix $version'; exit 0 }`n# '$prefix $version'"
    }
    Write-Fixture 'mcp/lait-mcp.csproj' "<Project><PropertyGroup><Version>$version</Version></PropertyGroup></Project>"
    Write-Fixture 'cli/lait.csproj' "<Project><PropertyGroup><Version>$version</Version></PropertyGroup></Project>"
    $page = 'site/index.html'
    Write-Fixture $page @"
<title>Local AI Toolkit</title><link href='data:,'><link href='guide.css'><script src="guide.js"></script>
<a id='Start' href="#%53tart">$version</a><a href='../README.md?view=1'>read</a>
<img src='one%20two.png'><a href='index.html#Start'>return</a>
<a href='https://github.com/kim-fung/local-ai-toolkit/blob/main/docs/install.md'>install</a>
"@
    Write-Fixture 'docs/guide/index.html' "<title>Local AI Toolkit</title><a id='Top' href='../../site/index.html#Start'>$version</a>"
    Write-Fixture 'site/guide.js' "throw new Error('Must not run')"
    Write-Fixture 'site/guide.css' 'body {background:url("one%20two.png")}'
    Write-Fixture 'site/one two.png' 'file presence only'
    Write-Fixture 'README.md' (@($version,'<img src="site/mark.svg" alt="">','![Home](site/explorer.png)',
        '<h1 align="center">Local AI Toolkit</h1>','git clone https://github.com/kim-fung/local-ai-toolkit.git','cd local-ai-toolkit') -join "`n")
    Write-Fixture 'site/mark.svg' 'file presence only'
    Write-Fixture 'site/explorer.png' 'file presence only'
    $null = & $check -FixtureRoot $fixture -ExpectedVersion $version
    try {
        $null = & $check -FixtureRoot $fixture -ExpectedVersion $other
        throw 'Missed mismatched release target'
    } catch { if (!$_.Exception.Message.StartsWith("Expected $other;")) { throw } }
    foreach ($file in 'lait.ps1','tools/project-entry.ps1') {
        Expect-Rejection $file " $version';" " $other';" 'expected static'
    }
    Expect-Rejection 'mcp/lait-mcp.csproj' $version $other 'expected one Version'
    Expect-Rejection 'cli/lait.csproj' $version $other 'expected one Version'
    Expect-Rejection 'cli/lait.csproj' "<Version>$version</Version>" '' 'expected one Version'
    Expect-Rejection 'cli/lait.csproj' '</PropertyGroup>' "<Version>$version</Version></PropertyGroup>" 'expected one Version'
    Expect-Rejection 'models/catalog/catalog.json' $version.Split('-')[0] '1.2.3' 'numeric version'
    Expect-Rejection "$PluginRoot/.claude-plugin/plugin.json" $version $other 'Plugin mismatch'
    foreach ($invalid in '1.0.0','1.0.0-beta.0','1.0.0-beta.01','1.0.0-unknown.1') {
        Expect-Rejection "$PluginRoot/plugin.json" $version $invalid 'Invalid plugin identity'
    }
    foreach ($file in $CatalogFiles) {
        Expect-Rejection $file "./$PluginRoot" './other' 'Catalog source mismatch'
        if (!$file.StartsWith('.agents/')) { Expect-Rejection $file $version $other 'Catalog source mismatch' }
    }
    foreach ($file in "$PluginRoot/LICENSE","$PluginRoot/skills/$PluginId/NOTICE.md") {
        $text = [IO.File]::ReadAllText("$fixture/$file")
        Expect-Rejection $file $text "$text!" 'Legal file mismatch'
    }
    Expect-Rejection 'CHANGELOG.md' $version $other 'current preview'
    Expect-Rejection 'docs/install.md' "-$version.zip" "-$other.zip" 'current preview'
    Expect-Rejection 'docs/maintainers/preview-checks.md' $version $other 'current preview'
    Expect-Rejection 'README.md' $version 'omitted' 'current preview'
    Expect-Rejection 'README.md' $version "$version 0.99.0-preview.1" 'current preview'
    Expect-Rejection 'README.md' 'site/mark.svg' 'https://example.invalid/mark.svg' 'local project mark'
    Expect-Rejection 'README.md' '![Home]' '![]' 'labeled Explorer'
    Expect-Rejection 'README.md' 'Local AI Toolkit' 'Other product' 'current product name'
    Expect-Rejection 'README.md' 'local-ai-toolkit.git' 'wrong.git' 'repository instructions'
    Expect-Rejection 'README.md' 'cd local-ai-toolkit' 'cd other' 'repository instructions'
    Expect-Rejection $page 'Local AI Toolkit' 'Other product' 'current product title'
    Expect-Rejection '.agents/plugins/marketplace.json' 'Local AI Toolkit Preview' 'Old Preview' 'Invalid catalog display'
    Expect-Rejection $page $version $other 'current preview'
    Expect-Rejection $page '#%53tart' '#start' 'fragment'
    Expect-Rejection $page 'id=''Start''' 'id=''Start'' id=''Start''' 'duplicate id'
    Expect-Rejection $page 'guide.js' 'Guide.js' 'mis-cased'
    Expect-Rejection $page 'one%20two.png' 'missing.png' 'missing'
    Expect-Rejection $page '../README.md' '../../README.md' 'outside checkout'
    Expect-Rejection $page 'guide.js' 'https://example.invalid/guide.js' 'local relative link'
    Expect-Rejection $page 'blob/main/docs/install.md' 'blob/main/docs/gone.md' 'missing'
    Expect-Rejection $page 'local-ai-toolkit/blob/main/docs/install.md' 'other/blob/main/docs/install.md' 'local relative link'
    Expect-Rejection 'docs/guide/index.html' '../../site/index.html#Start' 'https://github.com/kim-fung/local-ai-toolkit' 'local relative link'
    Expect-Rejection 'docs/guide/index.html' '#Start' '#Gone' 'fragment'
    Expect-Rejection 'docs/guide/index.html' $version $other 'current preview'
    Expect-Rejection 'site/guide.css' 'one%20two.png' 'gone.png' 'missing'
    'Preview consistency mutation tests passed.'
} finally {
    if ([IO.Directory]::Exists($fixture)) { [IO.Directory]::Delete($fixture, $true) }
}
