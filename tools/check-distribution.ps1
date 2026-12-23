#Requires -Version 7.4
param([switch]$Json, [string]$FixtureRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$root = if ($FixtureRoot) { [IO.Path]::GetFullPath($FixtureRoot) } else { Split-Path $PSScriptRoot }
$inventory = [ordered]@{}
$routes = @()
# Scope fingerprints, not evidence of permission. Check the starter list before following it.
$expected = @{
    'windows-local-ai'='5E1C64F22CEAABF6BF989A666E401853984EB0289E870FCEE5641293550B6DA0'
    sdk='7356EA0AB3F1BF9B41AAEAB49EAE6D5A065BFF3E8A1130A91EFCA2609186735D'
    'windows-local-ai-verify'='2AD1A919BBB9C8572B0D861945DD8D0408121EA3868D8A4E4BF81CF615425442'
    'windows-local-ai-migrate'='67CD3215A08877B1DB7A320FAAC950F1F15DF3FB41342E05ABB94415737FD812'
    plugin='7CD679B2DDA4B2DF07018D759E1E37495CEB1CAB619FFA6D64D892F051517222'
    catalog='692DB1E45E509D9AAFA47A72CEEBFA5F82DF757CBD37B41760699BBAC5C0A82F'
    models='1AB522356E2E104B437EA1DA02F5912CFEA737CE0E7426186C246F7FCE363EEF'
    guide='EC4D0835DC72B874E12CDD67FE9B231BC2951B0C9B851EAAA9DBA24DB0BFDCCB'
    starters='8B0E82BA750227399538F849935344FCE1C0201EC92438C3B0E8C79353FB8D0A'
    dotnet='2B52F155186E75144E1B9FB5486223BED3D03C73798BBC404789E07AEF0A5F2B'
    electron='A547B241B16E0C6F3CB02AAC4D9CF89F103646D674CDCC873CA5A207D2F5AA2C'
    winui='6F144B0005F6BAB7DF70E8AFCE4C51C9CB4E0B2EBFDF3ABD14C3821D64DF2D14'
    source='723035F9D8696BCA9951B39EEA5ECB7ED97E29AFC8D6CB6B59DD93832048C5C7'
    register='FAE7B1BFC2A487273F70162CE1708F30ED624A0A6DC748C915110B576D64CD28'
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

    Add-Review models @('models/catalog/catalog.json','examples/pretrained/assets.json','examples/local-caption/assets.ps1','examples/local-caption/Caption.cs',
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
        'SECURITY.md','docs/package-licenses.md','docs/gpt2-license.txt','tools/sdk-contracts.json','examples/ort-runtime.ps1','tools/test-vision-fixture.ps1',
        'docs/branding/README.md','docs/branding/social-preview.svg','docs/branding/social-preview.png',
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
    Add-Review register @('docs/dependency-notices.md','THIRD-PARTY-NOTICES.md','docs/transformers-license.txt') 'Reconcile all open rights and notice questions with the reviewed scope.'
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
        confidentialReporting='GitHub private vulnerability reporting is not verified. Enable and test after separately approved public visibility, before release. See SECURITY.md.'
        acceptance='Obtain human acceptance and target-specific evidence for the intended scope. See docs/compatibility.md.'
    }
    transition=[ordered]@{
        reporting='github-only'; liveChecksPerformed=$false
        visibility='blocked'; beforeVisibility=@('source-and-history-rights','scope-acceptance','operator-and-responder-readiness','owner-authorization')
        beforeRelease=@('private-reporting-verified','exact-artifact-approval')
        community='inactive'
    }
    problem=$problem; routes=$routes; inventory=$inventory
}
if ($Json) { ConvertTo-Json -InputObject $report -Depth 8 }
else {
    "Publication blocked ($($report.status)). Private tests not assessed. Explicit release approval required."
    'Visibility blocked: review source and history rights, scope acceptance, operator and responder readiness and owner authorization first. No live settings checked.'
    foreach ($hold in $report.projectHolds.Values) { "All routes: $hold" }
    if ($problem) { $problem }
    foreach ($route in $routes) { "$($route.route): blocked by $($route.blockers -join ', ')" }
    foreach ($key in $inventory.Keys) { "$key`: $($inventory[$key].action)" }
    'See docs/dependency-notices.md and docs/distribution.md.'
}
if ($problem) { exit 1 }
exit 2
