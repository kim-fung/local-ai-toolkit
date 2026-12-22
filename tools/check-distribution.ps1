#Requires -Version 7.4
param([switch]$Json, [string]$FixtureRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$root = if ($FixtureRoot) { [IO.Path]::GetFullPath($FixtureRoot) } else { Split-Path $PSScriptRoot }
$inventory = [ordered]@{}
$routes = @()
# Scope fingerprints, not evidence of permission. Check the starter list before following it.
$expected = @{
    'windows-local-ai'='2588697A1E3218D8D1D7D9E1B76F8473A7361F1925F2ED5E2AD81D89191668C1'
    sdk='9F2D600E564AE8329D2C3337A1F303449F5C257D93F78F73AC314F7D02A62209'
    'windows-local-ai-verify'='D9A827C911D7DF4EA4E3F1D516E2BE898F680A2A491E599A9A1EA171C09119F8'
    'windows-local-ai-migrate'='6260B03437C5E88AB51ADC5F9614DBC548035683B7235C876DE0843DF97AA685'
    plugin='803B77B1994FC204C13C90E2816F1ACE7F1D41CE8AA1E3543DCD5730C13B7EB2'
    catalog='490B8F17F12CD1304E88DE82968371653189E83EA091DE5A6326C8588F6D79A4'
    models='17CED576841B8AA872DE1FF05FB9F87D61226920D45EFDF0A37E698425E8DE64'
    guide='D599152CCDC70728353BE3B66AF1C13DE33301DBBADFD0F4FF784A838D3CFEFA'
    starters='825DD7B7A04BCDFD76222A71DDA387DF5E5D42E8B485B32D40E5E81A059BC645'
    dotnet='E5A3239233A89FC200A8DC3723A4DFF527ECB1094C8C9AD6590E69D695D33FAC'
    electron='9B9501C95572587363B36057B4D885DB7CDA394A468BE855902087B603D22642'
    winui='87F4EE775FC3B44CF5CA8DED7E21E705EB9D20575D846BF954AFB06B79D686DE'
    source='E4280AA69BB32C83BE6C1737324DA188B7D9CAE73847CE50A6042077C4A3413E'
    register='65754BA7CD82DC0BCE0D7C056786BFACA37F6DFDB38E8E06A516AE78EFD177DD'
}
$problem = 'Check the collection manifests, allowlist and nested LICENSE and NOTICE.md copies.'

function Add-Review($id, [string[]]$files, $action) {
    $lines = foreach ($file in $files) {
        $path = $root
        foreach ($part in $file.Split('/')) {
            if ($part -cnotmatch '^[a-zA-Z0-9_.-]+$' -or $part -in '.', '..') { throw 'Invalid review path' }
            $path = Join-Path $path $part
            if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked input' }
        }
        "$file $((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash)"
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes($lines -join "`n")
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    $inventory[$id] = [ordered]@{ files=$files; sha256=$digest; action=$action }
}

function Route($name, [string[]]$reviews) {
    [ordered]@{ route=$name; publication='blocked'; blockers=$reviews + 'explicit-release-approval' }
}

try {
    Assert-Collection $root
    $problem = 'Restore the review inputs listed in docs/dependency-notices.md. Reject links and check template paths.'
    foreach ($id in $SkillFiles.Keys) {
        $files = @($SkillFiles[$id] | ForEach-Object { "$PluginRoot/skills/$id/$_" })
        Add-Review $id $files 'Trace reused skill content and verify attribution inside this standalone folder.'
        $reviews = @($id)
        if ($id -ceq $PluginId) {
            Add-Review sdk @($files -cmatch '/(windows-ml|windows-ai-apis|foundry-local)\.md$') 'Compare the five C# samples with upstream code and documentation; include required credits.'
            $reviews += 'sdk'
        }
        $routes += Route $id $reviews
    }
    Add-Review plugin @($PluginFiles | ForEach-Object { "$PluginRoot/$_" }) 'Check manifest attribution and notices at the plugin and nested roots.'
    Add-Review catalog $CatalogPayload 'Verify catalog descriptions, branding and notices at every delivery root.'
    $routes += Route plugin (@($SkillFiles.Keys) + 'sdk' + 'plugin')
    $routes += Route catalog @($inventory.Keys)

    Add-Review models @('models/catalog/catalog.json','examples/pretrained/assets.json','examples/local-caption/assets.ps1',
        'examples/cached-qwen/pins.psd1','examples/cached-qwen/Tokenizer.cs','examples/cached-qwen/README.md',
        'examples/genai-direct/Program.cs','examples/larger-model/run.ps1') 'Trace metadata, prompt formats, tokenizer code and recorded output separately from external weights.'
    $guide = @('index.html','guide.css','guide.js','mark.svg','office-guide.png','explorer.png')
    Assert-Payload "$root/site" $guide
    Add-Review guide @($guide | ForEach-Object { "site/$_" }) 'Confirm screenshot permissions, privacy, controls, icons, fonts and branding before reuse.'
    $routes += Route 'offline-guide' 'guide'
    Add-Review starters (@('templates/inputs.json','tools/project-entry.ps1') + $LegalFiles) 'Verify the generated file list and both legal texts in each actual output.'
    if ($inventory.starters.sha256 -cne $expected.starters) { $problem = 'Review drift: check the starter list, launcher and legal files.'; throw 'Review drift' }
    $inputs = Read-Manifest $root 'templates/inputs.json'
    Assert-Keys $inputs @('dotnet','electron','winui') 'starter frameworks'
    $actions = @{
        dotnet='Document the inline PNG generator and review copied code.'
        electron='Review copied scripts and distinguish separately installed dependencies from bundled ones.'
        winui='Review the feed, lock graph and applicable native and runtime notices.'
    }
    foreach ($name in $inputs.Keys) {
        Add-Review $name @($inputs[$name] | ForEach-Object { "templates/$name/$_" }) $actions[$name]
        $routes += Route "starter-$name" @('starters',$name)
    }
    # Pin the SDK closure explicitly rather than following paths in a changed manifest.
    # Both SearchAdapter files are also standalone adapters; hash each only once here.
    Add-Review source @(
        'SECURITY.md','tools/sdk-contracts.json','examples/ort-runtime.ps1',
        'examples/genai-direct/runtime.psd1','examples/winui-local-ai/feed.csv','examples/meeting-assistant/README.md',
        'examples/desktop-ocr/packages.lock.json','examples/dotnet-local-pipeline/packages.lock.json',
        'examples/foundry-local-notes/managed.lock.json','examples/foundry-local-notes/packages.lock.json',
        'examples/image-studio/packages.lock.json','examples/knowledge-assistant/packages.lock.json',
        'examples/local-ai-explorer/packages.lock.json','examples/meeting-assistant/packages.lock.json',
        'examples/winui-local-ai/packages.lock.json',
        'src/inputs.json','LICENSE','NOTICE.md','src/Directory.Build.props','src/NuGet.Config',
        'src/LocalPipeline/LocalPipeline.csproj','src/LocalPipeline/CaptionReview.cs','src/LocalPipeline/Notices.cs',
        'src/LocalPipeline/PassageSearch.cs','src/LocalPipeline/Pipeline.cs',
        'src/javascript/search.mjs','src/javascript/captions.mjs',
        'src/SearchAdapter/LocalSearch.cs','src/SearchAdapter/local-search.mjs',
        'src/FeatureAdapters/LocalChat.cs','src/FeatureAdapters/local-chat.mjs',
        'src/FeatureAdapters/LocalExtraction.cs','src/FeatureAdapters/local-extraction.mjs',
        'src/FeatureAdapters/LocalKnowledge.cs','src/FeatureAdapters/local-knowledge.mjs',
        'src/FeatureAdapters/LocalOcr.cs','src/FeatureAdapters/local-ocr.mjs',
        'src/FeatureAdapters/LocalSummarize.cs','src/FeatureAdapters/local-summarize.mjs',
        'src/MediaAdapters/LocalCaption.cs','src/MediaAdapters/local-caption.mjs',
        'src/MediaAdapters/LocalClassification.cs','src/MediaAdapters/local-classification.mjs',
        'src/MediaAdapters/LocalEmbeddings.cs','src/MediaAdapters/local-embeddings.mjs',
        'src/MediaAdapters/LocalTranscription.cs','src/MediaAdapters/local-transcription.mjs'
    ) 'Compare the full export with the selected SDK, adapter, example, dependency and security inputs and review outstanding notices.'
    $routes += Route source @($inventory.Keys)
    $problem = 'Review drift: compare the inventory with docs/dependency-notices.md and repeat the affected reviews.'
    Add-Review register @('docs/dependency-notices.md') 'Reconcile all open rights and notice questions with the reviewed scope.'
    Assert-Keys $inventory @($expected.Keys) 'review groups'
    foreach ($key in $inventory.Keys) {
        if ($inventory[$key].sha256 -cne $expected[$key]) { $problem += " Changed group: $key."; throw 'Review drift' }
    }
    $problem = $null
} catch {
    $routes = @()
}
$report = [ordered]@{
    status=if ($problem) { 'invalid' } else { 'pending-human-review' }
    publication='blocked'; privateTests='not-assessed'; releaseApproval='required'
    projectHolds=[ordered]@{
        confidentialReporting='No confidential reporting route is available. See SECURITY.md.'
        acceptance='Obtain human acceptance and target-specific evidence for the intended scope. See docs/compatibility.md.'
    }
    problem=$problem; routes=$routes; inventory=$inventory
}
if ($Json) { ConvertTo-Json -InputObject $report -Depth 8 }
else {
    "Publication blocked ($($report.status)). Private tests not assessed. Explicit release approval required."
    foreach ($hold in $report.projectHolds.Values) { "All routes: $hold" }
    if ($problem) { $problem }
    foreach ($route in $routes) { "$($route.route): blocked by $($route.blockers -join ', ')" }
    foreach ($key in $inventory.Keys) { "$key`: $($inventory[$key].action)" }
    'See docs/dependency-notices.md and docs/distribution.md.'
}
if ($problem) { exit 1 }
exit 2
