#Requires -Version 7.0
# No project builds, model loads or package restores in this module.
function Get-ChangeId([string]$Text) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}

function Invoke-Integration {
    param([string]$Action,[string]$Capability,[string]$Project,[switch]$InspectProject,
          [switch]$Integrate,[switch]$Plan,[switch]$Apply,[string]$ExpectedPlan,[switch]$Undo,[string]$Provider,[ref]$Change)
    if ($Action -eq 'analyze') {
        Show-ProjectSummary (Read-ProjectSummary $Project)
        return
    }
    $goals=@{
        search='Rank authorized passages. First prove a keyword hit and a no-match. Compare a pinned MiniLM encoder via Windows ML or direct ONNX Runtime on labeled paraphrases. Reject any new wrong passage before enabling.'
        knowledge='Retrieve before composing. Check every cited passage against its revision and current permission. Abstain on conflicts; retain source search when generation fails.'
        chat='Compare a pinned, locally staged Foundry Local model with an approved embedded GGUF. Buffer the draft until accepted. Cancel and discard interrupted turns.'
        summarize='Keep the original beside an editable draft. Compare an extractive fallback with local generation. Check every number, negation and unresolved question.'
        extraction='Validate typed fields against the exact source. Prefer deterministic parsing for quantities and dates. An invalid or ambiguous value requires manual confirmation.'
        classification='Return scores against the exact label set and revision. Check raw shape, label order, thresholds and an unsupported image separately.'
        caption='Generate a description, not a class label. Verify object, relationship and color on labeled scenes. Keep human descriptions separate from provisional output.'
        transcription='Transcribe an approved audio sample locally. Keep partial text out of the final transcript. Verify timestamps, language, silence and cancellation.'
        embeddings='Pin the encoder, revision, vocabulary, pooling and width as one contract. Reindex existing documents on change. Reject invalid or mismatched vectors.'
        vision='Choose classification for labels and image description for a sentence. Compare known objects and relationships, then check for unsupported details.'
        ocr='Check process identity, exact language and image dimensions. Verify dates and totals; preserve manual corrections if recognition fails.'
        speech='Separate transcription from synthesis. Check installed languages, microphone consent and retention. Keep manual input available.'
    }
    if (!$goals.ContainsKey($Capability)) { Reject-Usage ('Choose: '+(($goals.Keys | Sort-Object) -join ', ')) }
    $source=if ($Capability -eq 'search') { 'SearchAdapter' }
        elseif ($Capability -in 'chat','summarize','knowledge','ocr','extraction') { 'FeatureAdapters' }
        elseif ($Capability -in 'classification','caption','transcription','embeddings') { 'MediaAdapters' }
    if ($Provider) {
        if ($Provider -ne 'foundry' -or $Capability -notin 'summarize','chat','knowledge') { Reject-Usage 'Use --provider foundry with summarize, chat or knowledge' }
        $source='FoundryAdapter'
    }
    if ($Action -eq 'add') {
        if (!$Integrate -or !$source -or $Apply -eq $Plan -or ($Apply -ne [bool]$ExpectedPlan)) {
            Reject-Usage 'Use add CAPABILITY --integrate with --plan or with --apply --expected-plan ID. Use --undo on both steps to remove.'
        }
        $InspectProject=$true
    }
    if (!$InspectProject) {
        'Dry run: no project access. Add --inspect-project to inspect a single root manifest and known root filenames.'
        $goals[$Capability]
        'Next: select one application root with a .csproj or package.json. Review the change and use the existing service boundary. Keep the previous action for rollback.'
        return
    }
    $info=Read-ProjectSummary $Project
    Show-ProjectSummary $info
    if ($Undo) {
        'Restore the previous caller first. After removal, verify its original behavior offline and keep the backup.'
    } else {
        $goals[$Capability]
        if ($info.Providers.Count) { 'Trace the existing provider and retain it when suitable. Do not assume a cloud or local endpoint from a package name.' }
        'Keep the app service boundary. Test a known answer, no answer, interrupted request and missing assets on a clean disconnected launch and restart.'
        'Reject a new critical error, unexpected network use or a missed resource budget. Restore the previous route and verify known output offline.'
    }
    if (!$source -or ((!$info.CanAdd -or ($Capability -ne 'search' -and !$info.ModernSyntax)) -and !$Undo)) {
        'Advice only: no supported automatic edit. Review the host entry point and use a separate companion if needed.'
        if ($Action -eq 'add') { throw 'This manifest is not eligible for automatic integration.' }
        return
    }
    if ($Provider -and $info.Kind -ne 'dotnet') { throw 'The Foundry Local adapter is C# only.' }
    $repo=Split-Path $PSScriptRoot
    if ($info.Root -eq $repo -or $info.Root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Use a separate project outside the toolkit. Choose a sibling directory, for example C:\work\Reader beside C:\work\local-ai-toolkit.'
    }
    $title=$Capability.Substring(0,1).ToUpperInvariant()+$Capability.Substring(1)
    $leaf=if ($info.Kind -eq 'dotnet') { "Local$title.cs" } else { "local-$Capability.mjs" }
    if ($Provider) { $title='Foundry'; $leaf='LocalFoundry.cs' }
    $adapter=Join-Path $repo "src/$source/$leaf"
    $folderName="Lait$title"
    $folder=Join-Path $info.Root $folderName
    $hash=(Get-FileHash -LiteralPath $adapter).Hash
    $operation=if ($Undo) { 'remove' } else { 'create' }
    $archive=''
    "Selected manifest: $(Join-Path $info.Root $info.ManifestName)"
    "Adapter path: $(Join-Path $folder $leaf)"
    $null=Get-StarterPath $folder -AllowMissing
    if ($Undo) {
        $items=@(Get-ChildItem -LiteralPath $folder -Force)
        if ($items.Count -ne 1 -or $items[0].Name -cne $leaf -or $items[0].PSIsContainer -or $items[0].LinkType) {
            throw 'Changed integration. Preserve edits and review manually.'
        }
        $installedHash=(Get-FileHash -LiteralPath $items[0].FullName).Hash
        if ($installedHash -cne $hash) {
            # The license-only upgrade must not strand an unchanged preview.1 installation.
            # Strip only the exact trusted source prefix, never normalize installed bytes.
            $header="/*`n"+[IO.File]::ReadAllText("$repo/LICENSE")+"*/`n`n"
            $current=[Text.UTF8Encoding]::new($false,$true).GetString([IO.File]::ReadAllBytes($adapter))
            # Node search before sigma folding, with and without the license header.
            $priorSearch=$leaf -ceq 'local-search.mjs' -and $installedHash -cin @(
                '97B5B8EBE7CF410CEA7FC26F36C0F627584D983375A128972575DC21684E45C1',
                'AE96ABADF509CB2187D0EF00AA953AAE35B0978E785227166C14C01380C93C72',
                'CAD2B19DDC99EB0C3F1D69BA464B0DA281559B6234A296F224432D950FAD36BC'
            )
            if (!$priorSearch -and (!$current.StartsWith($header,[StringComparison]::Ordinal) -or
                (Get-ChangeId $current.Substring($header.Length)) -cne $installedHash)) {
                throw 'Changed integration. Preserve edits and review manually.'
            }
            $hash=$installedHash
            'Legacy adapter: recognized content. Recovery preserves the original bytes.'
        }
        for ($n=1; $n -le 100; $n++) {
            $candidate="$($info.Root)-lait-removed-$n"
            if (!(Test-Path -LiteralPath $candidate)) { $archive=$candidate; break }
        }
        if (!$archive) { throw 'No free recovery destination. Preserve all backups.' }
        "Move $folderName/ to: $archive. Remove any caller references yourself first."
    } elseif (Test-Path -LiteralPath $folder) { throw "$folderName already exists. No overwrite." }
    elseif ([IO.File]::Exists((Join-Path $info.Root $leaf))) { throw "This project already has $leaf, so a second copy would not compile. Use the one it has." }
    $reviewPath=if ($Undo) { $items[0].FullName } else { $adapter }
    "Change: $operation $folderName/$leaf ($((Get-Item -LiteralPath $reviewPath).Length) bytes). No package, model or build-file changes."
    $reviewName=if ($Undo) { "$folderName/$leaf" } else { "src/$source/$leaf" }
    "Review $reviewName SHA256 $hash"
    if (!$Undo) {
        if ($Provider) {
            "Working summaries, chat and document answers from one file. After applying, run: dotnet add package Microsoft.AI.Foundry.Local --version 2.5.0 (about 270 MB of packages). To point at likely mistakes in summaries, also copy src/SummaryCheck/SummaryCheck.cs. See src/FoundryAdapter/README.md for the calls."
        } elseif ($Capability -ne 'search') {
            "Use $folderName/$leaf from the existing action. Review src/$source/README.md for caller examples and provider prerequisites. No runtime or model is bundled."
        } elseif ($info.Kind -eq 'dotnet') { 'Call Lait.Integration.LocalSearch.Find(query, passages) from the existing search action. Confirm the SDK compile glob.' }
        else { 'Import find from ./LaitSearch/local-search.mjs in your existing search action. Await find(query, passages).' }
    }
    $id=Get-ChangeId (ConvertTo-Json -Compress -InputObject @("lait-$(if ($Provider) {'foundry'} else {$Capability})-1",$operation,$info.Root,$info.ManifestName,$info.Digest,$leaf,$hash,$archive))
    if ($PSBoundParameters.ContainsKey('Change')) {
        $Change.Value=[ordered]@{
            planId=$id;operation=$operation;manifestPath=(Join-Path $info.Root $info.ManifestName)
            manifestSha256=$info.Digest;adapterPath=(Join-Path $folder $leaf);adapterSha256=$hash
            backupPath=$(if ($Undo) { $archive } else { $null })
        }
    }
    "Plan ID: $id"
    if (!$Apply) {
        $flags=if ($Undo) { '--integrate --undo' } else { '--integrate' }
        if ($Provider) { $flags='--provider foundry '+$flags }
        "Review the source and plan. No writes. Apply only with $flags --apply --expected-plan ID."
        return
    }
    if ($ExpectedPlan -cne $id) { throw 'Stale or incorrect plan. Recreate and review the plan.' }
    if ($Undo) {
        [IO.Directory]::Move($folder,$archive)
        'Removed the unchanged adapter and retained the previous files in the sibling backup.'
        return
    }
    $stage=Join-Path $info.Root ('.lait-'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $stage
    try {
        $copy=Join-Path $stage $leaf
        [IO.File]::Copy($adapter,$copy,$false)
        if ((Get-FileHash -LiteralPath $copy).Hash -cne $hash -or
            (Get-FileHash -LiteralPath (Join-Path $info.Root $info.ManifestName)).Hash -cne $info.Digest) { throw 'Inputs changed during staging.' }
        [IO.Directory]::Move($stage,$folder)
    } finally {
        if ([IO.Directory]::Exists($stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
    "Added the $(if ($Provider) {'Foundry Local'} else {$Capability}) adapter. Connect the caller and run the approved project tests. No build, model or live app was run."
}
