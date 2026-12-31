#Requires -Version 7.4
param([switch]$Json, [string]$FixtureRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/collection.ps1"
$root = if ($FixtureRoot) { [IO.Path]::GetFullPath($FixtureRoot) } else { Split-Path $PSScriptRoot }
$inventory = [ordered]@{}
$routes = @()
# Scope fingerprints, not evidence of permission. Check the starter list before following it.
$expected = @{
    'local-ai-toolkit'='1EC15A510414238EA0714B2C8FAA778E855344B7661BF76D9332DD1709CFFA56'
    sdk='5C7DF0E0D432E0D9ECA319DA39415C21F8A332F36A187D6F4E7B45393F4F128D'
    'local-ai-toolkit-verify'='1142CEBDCC2C4DB7FAB0AB969A03DC7B673CD112A71CB50DD52E6D15FC3B9B08'
    'local-ai-toolkit-migrate'='341664B19186D8D6616DD3B4557135D234FF657024E90278BB5046FE402A21FD'
    plugin='4F1CD3C6892C2E9BDE9ABAD4C85A987E8F689052C5A4AC0407AFD53FB4073A45'
    catalog='15BCF486B68B07379D6626B5189CF3839C72807B03740800CEE76A501AFE38C1'
    models='707BA6926C6718B0B99322F54D9BC4C9266DD63EFEB0205D68C98A45A6F9741C'
    guide='5335F97635407177DED3E2B55C57ACD63E47B309372F86D629DB6632B624AC2B'
    starters='5FF5AD49A7F289330870134FCAA3E0CF7CF3C003258D135698E63E60DFA21A7A'
    dotnet='13FDEE94F4A12F3BF8B90BE548C9F29A16BDF4DAD33ADC46BDE9C91964C1BBC2'
    electron='9553A6CC615C0417F4D8D6C3537469EF0E9B7A3B2FAD011944A396FB4D7FA84E'
    foundry='E92143751309A51CF8F40B5E49CE5A2C0E3FF7F93F0B9BC71420416872A7BF18'
    server='D8EE44D504192C16A2A2CF3481A1B90426737589B0A0837A201216839C047B62'
    winui='B88B7F2FC99230F15067AA846B82CBCAEB47A7B7CBF5BFB7A8AE6A684E559825'
    source='BB0F023D468081075EA5A47334ED1A0B59D8747FD9760658E7ABAC47369A454B'
    register='EAEA7B65A065A86F5D744AB3C3F2DEBC8264FDE37FF8003181D7BC94B79ED646'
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
    $site = @('index.html','site.css','site.js','mark.svg','explorer.png','home-light.png','home-dark.png','foundry-light.png','foundry-dark.png','knowledge-light.png','knowledge-dark.png','models-light.png','models-dark.png')
    $guide = @('index.html','guide.css','guide.js','office-guide.png')
    Assert-Payload "$root/site" $site
    Assert-Payload "$root/docs/guide" $guide
    Add-Review guide (@($site | ForEach-Object { "site/$_" }) + @($guide | ForEach-Object { "docs/guide/$_" })) 'Confirm screenshot permissions, privacy, controls, icons, fonts and branding before reuse.'
    $routes += Route 'offline-guide' 'guide'
    Add-Review starters (@('templates/inputs.json','tools/project-entry.ps1') + $LegalFiles) 'Verify the generated file list and both legal texts in each actual output.'
    if ($inventory.starters.sha256 -cne $expected.starters) { $problem = 'Review drift: check the starter list, launcher and legal files.'; throw 'Review drift' }
    $inputs = Read-Manifest $root 'templates/inputs.json'
    Assert-Keys $inputs @('dotnet','electron','foundry','server','winui') 'starter frameworks'
    $actions = @{
        dotnet='Document the inline PNG generator and review copied code.'
        electron='Review copied scripts and distinguish separately installed dependencies from bundled ones.'
        foundry='Review the Foundry Local package terms, native libraries and model license display.'
        server='Review copied code. The app has no packages.'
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
        'examples/local-ai-explorer/packages.lock.json','examples/local-ai-explorer/Workers/Foundry/packages.lock.json',
        'examples/local-ai-explorer/packages.net10.lock.json','examples/local-ai-explorer/Workers/Foundry/packages.net10.lock.json','examples/meeting-assistant/packages.lock.json',
        'examples/winui-local-ai/packages.lock.json',
        'src/inputs.json','LICENSE','NOTICE.md','src/Directory.Build.props','src/NuGet.Config',
        'src/LocalPipeline/LocalPipeline.csproj','src/LocalPipeline/CaptionReview.cs','src/LocalPipeline/Notices.cs',
        'src/LocalPipeline/PassageSearch.cs','src/LocalPipeline/Pipeline.cs',
        'src/javascript/search.mjs','src/javascript/captions.mjs',
        'src/SearchAdapter/LocalSearch.cs','src/SearchAdapter/local-search.mjs',
        'src/FoundryAdapter/LocalFoundry.cs','src/SummaryCheck/SummaryCheck.cs',
        'src/LocalServer/LocalServer.cs','src/LocalServer/local-server.mjs',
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
        confidentialReporting='GitHub private vulnerability reporting is enabled. End-to-end testing is deferred. Review reporting status before release. See SECURITY.md.'
        acceptance='Obtain human acceptance and target-specific evidence for the intended scope. See docs/compatibility.md.'
    }
    transition=[ordered]@{
        reporting='github-only'; liveChecksPerformed=$false
        visibility='public'; beforeVisibility=@()
        beforeRelease=@('review-reporting-status','exact-artifact-approval')
        community='open'
    }
    problem=$problem; routes=$routes; inventory=$inventory
}
if ($Json) { ConvertTo-Json -InputObject $report -Depth 8 }
else {
    "Publication blocked ($($report.status)). Private tests not assessed. Explicit release approval required."
    'Public source and community contributions are open. Release approval is separate. No live settings checked.'
    foreach ($hold in $report.projectHolds.Values) { "All routes: $hold" }
    if ($problem) { $problem }
    foreach ($route in $routes) { "$($route.route): blocked by $($route.blockers -join ', ')" }
    foreach ($key in $inventory.Keys) { "$key`: $($inventory[$key].action)" }
    'See docs/dependency-notices.md and docs/distribution.md.'
}
if ($problem) { exit 1 }
exit 2
