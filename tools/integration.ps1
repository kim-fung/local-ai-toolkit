#Requires -Version 7.0
# No project builds, model loads or package restores in this module.
function Get-ChangeId([string]$Text) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text)))
}

function Invoke-Integration {
    param([string]$Action,[string]$Capability,[string]$Project,[switch]$InspectProject,
          [switch]$Integrate,[switch]$Plan,[switch]$Apply,[string]$ExpectedPlan,[switch]$Undo)
    if ($Action -eq 'analyze') {
        Show-ProjectSummary (Read-ProjectSummary $Project)
        return
    }
    $goals=@{
        search='Rank authorized passages. Start with all-term keyword matching. Compare a local MiniLM encoder via Windows ML or direct ONNX Runtime on labeled paraphrases.'
        knowledge='Retrieve before composing. Check every cited passage against its revision and current permission. Abstain on conflicts; retain source search when generation fails.'
        chat='Compare a pinned, locally staged Foundry Local model with an approved embedded GGUF. Buffer the draft until accepted. Cancel and discard interrupted turns.'
        vision='Choose classification for labels and image description for a sentence. Compare known objects and relationships, then check for unsupported details.'
        ocr='Check process identity, exact language and image dimensions. Verify dates and totals; preserve manual corrections if recognition fails.'
        speech='Separate transcription from synthesis. Check installed languages, microphone consent and retention. Keep manual input available.'
    }
    if (!$goals.ContainsKey($Capability)) { Reject-Usage 'Choose search, knowledge, chat, vision, ocr or speech' }
    if ($Action -eq 'add') {
        if (!$Integrate -or $Capability -ne 'search' -or $Apply -eq $Plan -or ($Apply -ne [bool]$ExpectedPlan)) {
            Reject-Usage 'Use add search --integrate with --plan or with --apply --expected-plan ID. Use --undo on both steps to remove.'
        }
        $InspectProject=$true
    }
    if (!$InspectProject) {
        'Dry run: no project access. Add --inspect-project to inspect a single root manifest and known root filenames.'
        $goals[$Capability]
        return
    }
    $info=Read-ProjectSummary $Project
    Show-ProjectSummary $info
    $goals[$Capability]
    if ($info.Providers.Count) { 'Trace the existing provider and retain it when suitable. Do not assume a cloud or local endpoint from a package name.' }
    'Keep the app service boundary. Test a known answer, no answer, interrupted request and missing assets on a clean disconnected launch and restart.'
    'Reject a new critical error, unexpected network use or a missed resource budget. Restore the previous route and verify known output offline.'
    if ($Capability -ne 'search' -or !$info.CanAdd) {
        'Advice only: no supported automatic edit. Review the host entry point and use a separate companion if needed.'
        if ($Action -eq 'add') { throw 'This manifest is not eligible for automatic integration.' }
        return
    }
    $repo=Split-Path $PSScriptRoot
    if ($info.Root -eq $repo -or $info.Root.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Use a separate project outside the toolkit.' }
    $leaf=if ($info.Kind -eq 'dotnet') { 'LocalSearch.cs' } else { 'local-search.mjs' }
    $adapter=Join-Path $repo "src/SearchAdapter/$leaf"
    $folder=Join-Path $info.Root 'WinAiSearch'
    $hash=(Get-FileHash -LiteralPath $adapter).Hash
    $operation=if ($Undo) { 'remove' } else { 'create' }
    $archive=''
    "Selected manifest: $(Join-Path $info.Root $info.ManifestName)"
    "Adapter path: $(Join-Path $folder $leaf)"
    $null=Get-StarterPath $folder -AllowMissing
    if ($Undo) {
        $items=@(Get-ChildItem -LiteralPath $folder -Force)
        if ($items.Count -ne 1 -or $items[0].Name -cne $leaf -or $items[0].PSIsContainer -or $items[0].LinkType -or
            (Get-FileHash -LiteralPath $items[0].FullName).Hash -cne $hash) { throw 'Changed integration. Preserve edits and review manually.' }
        for ($n=1; $n -le 100; $n++) {
            $candidate="$($info.Root)-winai-removed-$n"
            if (!(Test-Path -LiteralPath $candidate)) { $archive=$candidate; break }
        }
        if (!$archive) { throw 'No free recovery destination. Preserve all backups.' }
        "Move WinAiSearch/ to: $archive. Remove any caller references yourself first."
    } elseif (Test-Path -LiteralPath $folder) { throw 'WinAiSearch already exists. No overwrite.' }
    "Change: $operation WinAiSearch/$leaf ($((Get-Item -LiteralPath $adapter).Length) bytes). No package, model or build-file changes."
    "Review src/SearchAdapter/$leaf SHA256 $hash"
    if (!$Undo) {
        if ($info.Kind -eq 'dotnet') { 'Call WinAi.Integration.LocalSearch.Find(query, passages) from the existing search action. Confirm the SDK compile glob.' }
        else { 'Import find from ./WinAiSearch/local-search.mjs in your existing search action. Await find(query, passages).' }
    }
    $id=Get-ChangeId (ConvertTo-Json -Compress -InputObject @('winai-search-1',$operation,$info.Root,$info.ManifestName,$info.Digest,$leaf,$hash,$archive))
    "Plan ID: $id"
    if (!$Apply) { 'Review the source and plan. No writes. Apply only with --integrate --apply --expected-plan ID.'; return }
    if ($ExpectedPlan -cne $id) { throw 'Stale or incorrect plan. Recreate and review the plan.' }
    if ($Undo) {
        [IO.Directory]::Move($folder,$archive)
        'Removed the unchanged adapter and retained the previous files in the sibling backup.'
        return
    }
    $stage=Join-Path $info.Root ('.winai-'+[guid]::NewGuid().ToString('N'))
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
    'Added the search adapter. Connect the caller and run the approved project tests. No build, model or live app was run.'
}
