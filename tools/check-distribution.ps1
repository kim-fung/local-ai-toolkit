#Requires -Version 7.4
param([switch]$Json, [string]$FixtureRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$root = if ($FixtureRoot) { [IO.Path]::GetFullPath($FixtureRoot) } else { Split-Path $PSScriptRoot }
$inventory = [ordered]@{}
$routes = @()
# Scope fingerprints, not evidence of permission. Check the starter list before following it.
$expected = @{
    'windows-local-ai'='9F0E3791D185508941FD7F406181299529656126094816BE79371B8E293FD239'
    sdk='429D538F067FE6474D2E9B4242F9EC9D819B5EEF96DEA1C18AE667A39249263F'
    'windows-local-ai-verify'='D9A827C911D7DF4EA4E3F1D516E2BE898F680A2A491E599A9A1EA171C09119F8'
    'windows-local-ai-migrate'='6260B03437C5E88AB51ADC5F9614DBC548035683B7235C876DE0843DF97AA685'
    plugin='6606B0443343908FDA7C57D75557A733B4BC3DEF753E551589FB547BD6DE00A8'
    catalog='D012097A7DAE6AE51BB2C984F3295CA7CEF5FACFABEA902FAD22959B247B173A'
    models='3EEA28DDC2F9431BEC647F402FC1F8688BC37E845BCCA06A15BF3F8B1895ED84'
    guide='C8B621B1DB1AE27B100DBB01F19532F6CCCDA3A6DDBB65A159D64E9F23C9D91A'
    starters='7E316393016EEDB5CB481C6E782388F0EEF2551EADF2FCAC95059015C2E5785A'
    dotnet='02845538A3E29F664B736274048A7D6901BA17CFACAA2CD4FB96287401E06E7F'
    electron='DD108B619EB20C299BAA26BC38DE639C0F8E4C972AD2233E1F9336C0EC23DE53'
    winui='BFCDFE40531259D8E29015696DB5F0276941E9B11BF4010EC90CC072BFCDEB47'
    source='34C6DB3031578E7CDB631C7DB6EBAC678AB33135BDB4CE8DA20FE575B97EE044'
    register='FF95AC912247066F46168A4A94CA25242C0F494E523DD05F9590668B18A3D528'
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
        'SECURITY.md','docs/package-licenses.md','tools/sdk-contracts.json','examples/ort-runtime.ps1',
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
