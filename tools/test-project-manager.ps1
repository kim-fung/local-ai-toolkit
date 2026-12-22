#Requires -Version 7.0
$ErrorActionPreference='Stop'
. "$PSScriptRoot/collection.ps1"
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('windows-local-ai/manager '+[guid]::NewGuid())
$checkout=Join-Path $scratch 'checkout'
$manager=Join-Path $checkout 'tools/manage-project.ps1'
$project=Join-Path $scratch 'project'
$id='windows-local-ai'
$cases=0
function Reject([scriptblock]$Run,[string]$Pattern) {
    $messages=@()
    try { & $Run | ForEach-Object { $messages+=$_ } } catch {
        if (($messages + $_.Exception.Message) -match 'PRIVATE-FIXTURE') { throw 'Diagnostic leaked fixture contents' }
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        $script:cases++
        return
    }
    throw "Expected refusal: $Pattern"
}
function Check($Condition,[string]$Label) {
    if (!$Condition) { throw "Failed: $Label" }
    $script:cases++
}
function Make([string]$Path) { [IO.Directory]::CreateDirectory($Path) | Out-Null }
function PlanId([string]$Preview) {
    if ($Preview -cnotmatch '(?m)^Plan ID: ([A-F0-9]{64})$') { throw 'Missing managed Plan ID' }
    $Matches[1]
}
function Inventory([string]$Folder) {
    Assert-Payload $Folder $SkillFiles[$id]
    ($SkillFiles[$id] | ForEach-Object { (Get-FileHash -LiteralPath (Join-Path $Folder $_)).Hash }) -join ':'
}
try {
    Make $project
    Make (Split-Path $manager)
    foreach ($file in $LegalFiles) {
        Copy-Item -LiteralPath (Join-Path (Split-Path $PSScriptRoot) $file) -Destination $checkout
    }
    foreach ($file in 'manage-project.ps1','collection.ps1','integration.ps1') {
        [IO.File]::Copy((Join-Path $PSScriptRoot $file),(Join-Path $checkout "tools/$file"))
    }
    $skills="$PluginRoot/skills"
    Make (Join-Path $checkout $PluginRoot)
    Copy-Item -LiteralPath (Join-Path (Split-Path $PSScriptRoot) $skills) -Destination (Join-Path $checkout $skills) -Recurse
    $source=Join-Path $checkout "$skills/$id/SKILL.md"
    $options=@{Project=$project; HostName='OpenCode'}
    $target=Join-Path $project ".opencode/skills/$id"
    $entry=Join-Path $target 'SKILL.md'
    $history=Join-Path $project ".windows-local-ai/.opencode/$id"
    # Recreate the pre-notice inventory, including an older entry to exercise rollback.
    $legacy="$scratch/legacy"
    $oldTarget="$legacy/.opencode/skills/$id"
    Make "$legacy/.opencode/skills"
    Copy-Item (Split-Path $source) $oldTarget -Recurse
    foreach ($name in $LegalFiles) { [IO.File]::Delete("$oldTarget/$name") }
    [IO.File]::AppendAllText("$oldTarget/SKILL.md",'older entry')
    $lines=foreach ($name in $SkillFiles[$id]) {
        if ($name -notin $LegalFiles) { "$name=$((Get-FileHash "$oldTarget/$name").Hash)" }
    }
    $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($lines -join "`n")))
    $legacyArgs=@{Project=$legacy;HostName='OpenCode'}
    Reject { & $manager @legacyArgs -Action Update -Apply } 'Missing: LICENSE'
    Make "$legacy/.windows-local-ai/.opencode/$id/00000001-$digest"
    $preview=(& $manager @legacyArgs -Action Update) -join "`n"
    Check ($preview -match 'Update files: SKILL.md, LICENSE, NOTICE.md' -and !(Test-Path "$oldTarget/LICENSE")) 'legacy preview'
    & $manager @legacyArgs -Action Update -Apply -ExpectedPlan (PlanId $preview) | Out-Null
    Check ((Inventory $oldTarget) -ceq (Inventory (Split-Path $source))) 'legacy upgrade'
    & $manager @legacyArgs -Action Rollback -Apply | Out-Null
    Assert-LegalFiles $checkout $oldTarget
    Check ([IO.File]::ReadAllText("$oldTarget/SKILL.md").EndsWith('older entry')) 'restore old source with notices'
    foreach ($name in $LegalFiles) { [IO.File]::Delete("$oldTarget/$name") }
    Reject { & $manager @legacyArgs -Action Update -Apply } 'Missing legal files'
    # Substitute inputs only in a disposable script. Never change HOME or the environment.
    $original=[IO.File]::ReadAllText($manager)
    $isolated=Join-Path $checkout 'tools/isolated.ps1'
    $fake=@{Home="$scratch\profile"; USERPROFILE="$scratch\alternate\"; LOCALAPPDATA="$scratch\local/"}
    foreach ($key in 'XDG_CONFIG_HOME','OPENCODE_CONFIG_DIR','CLAUDE_CONFIG_DIR','CODEX_HOME','COPILOT_HOME') {
        $fake[$key]="$scratch\$key/./\"
    }
    $fixture=$original.Replace('$HOME','$($fake.Home)') -replace '\$env:(\w+)', { '$($fake.' + $_.Groups[1].Value + ')' }
    [IO.File]::WriteAllText($isolated,$fixture)
    foreach ($root in @("$scratch\profile\.config\opencode","$scratch\profile\.config","$scratch\alternate\.config") + @(
        foreach ($key in $fake.Keys) { if ($key -notin 'Home','USERPROFILE','LOCALAPPDATA') { "$scratch\$key" } }
    )) {
        Make "$root\child"
        $before=@(Get-ChildItem -Force -Recurse -LiteralPath $root).FullName -join '|'
        foreach ($candidate in "$root/", "$root\child") {
            Reject { & $isolated -Project $candidate -HostName Claude -Action Install -Apply } 'protected'
        }
        Check ((@(Get-ChildItem -Force -Recurse -LiteralPath $root).FullName -join '|') -ceq $before) 'no protected writes'
    }
    foreach ($root in "$scratch\profile","$scratch\alternate","$scratch\local") {
        Make $root
        Reject { & $isolated -Project $root -HostName Claude -Action Install -Apply } 'Protected global root'
        Check (![IO.Directory]::Exists("$root\.claude") -and ![IO.Directory]::Exists("$root\.windows-local-ai")) 'no global writes'
    }
    foreach ($folder in "$scratch\profile\projects\demo","$scratch\local\Temp\demo","$scratch\CODEX_HOME-sibling") {
        Make $folder
        & $isolated -Project $folder -HostName Copilot -Action Install -Apply | Out-Null
        Check ([IO.File]::Exists("$folder\.github\skills\$id\SKILL.md")) 'allowed project boundary'
    }
    $plan=(& $manager @options -Action Install) -join "`n"
    $installId=PlanId $plan
    Reject { & $manager @options -Action Install -ExpectedPlan $installId } 'only with -Apply'
    Reject { & $manager @options -Action Doctor -Apply -ExpectedPlan $installId } 'only with -Apply'
    Reject { & $manager @options -Action Install -Apply -ExpectedPlan '' } 'exact 64-character'
    Reject { & $manager @options -Action Install -Skill windows-local-ai-verify -Apply -ExpectedPlan $installId } 'Stale.*Preview again'
    Make "$scratch/second"
    Reject { & $manager -Project "$scratch/second" -HostName OpenCode -Action Install -Apply -ExpectedPlan $installId } 'Stale'
    Check (!(Get-ChildItem -Force -LiteralPath "$scratch/second")) 'other destination untouched'
    Check ($plan -match 'Dry run' -and $plan.Contains("Install files: $($SkillFiles[$id] -join ', ')") -and $plan -match 'trusted.*-Apply') 'reviewable install plan'
    Reject { & $manager @options -Action Doctor -Apply } 'not installed.*-Action Install without -Apply'
    Reject { & $manager @options -Action Update -Apply } 'Install first'
    Reject { & $manager @options -Action Rollback -Apply } 'No history'
    Reject { & $manager @options -Action Install -Apply -Skill '../bad' } 'Unknown skill'
    Reject { & $manager -Project "$project/../project" -HostName Claude -Action Install -Apply } 'traversal'
    Reject { & $manager -Project "$project/missing" -HostName Claude -Action Install -Apply } 'existing local'
    Reject { & $manager -Project (Split-Path $source) -HostName Claude -Action Install -Apply } 'outside the source'
    $unexpected=Join-Path (Split-Path $source) 'extra'
    Make $unexpected
    Reject { & $manager @options -Action Install -Apply } 'Unexpected directory'
    [IO.Directory]::Delete($unexpected)
    Check (@(Get-ChildItem -Force -LiteralPath $project).Count -eq 0) 'previews and refusals wrote nothing'
    $state=Join-Path $project '.windows-local-ai'
    $sink=Join-Path $scratch 'sink'
    Make $sink
    New-Item -ItemType Junction -Path $state -Target $sink | Out-Null
    try { Reject { & $manager @options -Action Install -Apply } 'Linked' }
    finally { [IO.Directory]::Delete($state) }
    Check (@(Get-ChildItem -Force -LiteralPath $sink).Count -eq 0) 'linked state untouched'
    $other=Join-Path $project '.opencode/skills/other/keep.txt'
    Make (Split-Path $other)
    [IO.File]::WriteAllText($other,'keep')
    & $manager -Project "$project/." -HostName opencode -Action install -Apply -ExpectedPlan $installId | Out-Null
    Reject { & $manager @options -Action Install -Apply -ExpectedPlan $installId } 'Stale'
    $removeId=PlanId ((& $manager @options -Action Uninstall) -join "`n")
    Reject { & $manager @options -Action Rollback -Apply -ExpectedPlan $removeId } 'Stale'
    $report=(& $manager @options -Action Doctor -Apply) -join "`n"
    Check ($report -match 'read-only' -and $report -match 'PASS: managed files match checkout.*active host origin') 'Doctor scope'
    $pending=Join-Path $history 'pending'
    Make $pending
    Reject { & $manager @options -Action Uninstall -Apply } 'interrupted'
    [IO.Directory]::Delete($pending)
    & $manager @options -Action Install -Apply | Out-Null
    $old=(Get-FileHash -LiteralPath $entry).Hash
    Check ($old -eq (Get-FileHash -LiteralPath $source).Hash) 'installed bytes'
    foreach ($file in $LegalFiles) {
        $legal=Join-Path $target $file
        $trusted=Join-Path (Split-Path $source) $file
        [IO.File]::AppendAllText($trusted,'PRIVATE-FIXTURE')
        Reject { & $manager @options -Action Update -Apply } 'Legal file mismatch:'
        [IO.File]::Copy((Join-Path $checkout $file),$trusted,$true)
        [IO.File]::AppendAllText($legal,'PRIVATE-FIXTURE')
        Reject { & $manager @options -Action Uninstall -Apply } "Edited installation.*$file"
        [IO.File]::Delete($legal)
        Reject { & $manager @options -Action Update -Apply } "Installation: Missing: $file"
        [IO.File]::Copy($trusted,$legal)
    }
    $duplicate=Join-Path $project ".agents/skills/$id"
    Make $duplicate
    Reject { & $manager @options -Action Doctor } 'Duplicate'
    [IO.Directory]::Delete($duplicate)
    $link=Join-Path $project '.claude'
    New-Item -ItemType Junction -Path $link -Target $sink | Out-Null
    try { Reject { & $manager @options -Action Uninstall -Apply } 'Linked' }
    finally { [IO.Directory]::Delete($link) }
    $hard=Join-Path $scratch 'hard'
    New-Item -ItemType HardLink -Path $hard -Target $entry | Out-Null
    try { Reject { & $manager @options -Action Update -Apply } 'Linked' }
    finally { [IO.File]::Delete($hard) }
    $extra=Join-Path $target 'extra.txt'
    [IO.File]::WriteAllText($extra,'local')
    Reject { & $manager @options -Action Uninstall -Apply } 'Unexpected file'
    [IO.File]::Delete($extra)
    $resource='references/proof.md'
    $installedResource=Join-Path $target $resource
    $checkoutResource=Join-Path (Split-Path $source) $resource
    $originalBytes=Inventory $target
    $savedResource=Join-Path $scratch 'saved.md'
    [IO.File]::Move($installedResource,$savedResource)
    Reject { & $manager @options -Action Doctor } 'Installation: Missing: references/proof\.md'
    Reject { & $manager @options -Action Update -Apply } 'Installation: Missing: references/proof\.md'
    [IO.File]::Move($savedResource,$installedResource)
    [IO.File]::Move($checkoutResource,$savedResource)
    Reject { & $manager @options -Action Update -Apply } 'Checkout: Missing: references/proof\.md'
    [IO.File]::Move($savedResource,$checkoutResource)
    [IO.File]::AppendAllText($entry,'PRIVATE-FIXTURE-local')
    Reject { & $manager @options -Action Uninstall -Apply -ExpectedPlan $removeId } 'Edited installation.*Preserve'
    foreach ($verb in 'Doctor','Install','Update','Rollback','Uninstall') {
        Reject { & $manager @options -Action $verb -Apply } 'edited.*checkout: SKILL\.md'
    }
    Check ([IO.File]::ReadAllText($entry).EndsWith('local')) 'preserved edits'
    $sourceBytes=[IO.File]::ReadAllBytes($source)
    [IO.File]::Copy($entry,$source,$true)
    Reject { & $manager @options -Action Update -Apply } 'Edited installation.*none; checkout also differs from recorded state'
    [IO.File]::WriteAllBytes($source,$sourceBytes)
    [IO.File]::Copy($source,$entry,$true)
    Check ((Inventory $target) -ceq $originalBytes -and @(Get-ChildItem -LiteralPath $history -Force).Count -eq 1) 'unsafe upgrades left installation and history intact'
    $baseline=Join-Path $scratch 'baseline checkout'
    Copy-Item -LiteralPath $checkout -Destination $baseline -Recurse
    [IO.File]::AppendAllText($checkoutResource,"`nPRIVATE-FIXTURE`n")
    Reject { & $manager @options -Action Doctor } 'differs from checkout: references/proof\.md\. Review.*-Action Update'
    [IO.File]::AppendAllText($source,"`nScratch revision`n")
    Reject { & $manager @options -Action Doctor } 'differs from checkout: SKILL\.md, references/proof\.md'
    Reject { & $manager @options -Action Install -Apply } 'Already managed'
    $plan=(& $manager @options -Action Update) -join "`n"
    $updateId=PlanId $plan
    $revision=[IO.File]::ReadAllBytes($source)
    [IO.File]::AppendAllText($source,'changed since preview')
    Reject { & $manager @options -Action Update -Apply -ExpectedPlan $updateId } 'Stale.*Preview again'
    [IO.File]::WriteAllBytes($source,$revision)
    Check ($plan -cmatch "Update files: SKILL\.md, references/proof\.md`n" -and $plan -notmatch 'PRIVATE-FIXTURE') 'exact update plan without contents'
    Check ((Get-FileHash -LiteralPath $entry).Hash -eq $old) 'update preview'
    # Throw after each successful move, with the recovery flag already set.
    $replacement=Inventory (Split-Path $source)
    $committed=@(Get-ChildItem -LiteralPath $history -Force).Name -join '|'
    foreach ($point in 'moved','published') {
        $marker='$'+$point+'=$true'
        $fault=Join-Path $checkout "tools/fail-$point.ps1"
        [IO.File]::WriteAllText($fault,$original.Replace($marker,"$marker`n        throw 'Injected $point'"))
        Reject { & $fault @options -Action Update -Apply -WarningAction SilentlyContinue } "Injected $point"
        Check ((Inventory $target) -ceq $originalBytes) "restored all files after $point"
        Reject { & $manager @options -Action Update -Apply } 'interrupted'
        Reject { & $manager @options -Action Doctor } 'interrupted'
        Check ((Inventory "$pending/stage") -ceq $replacement) "retained replacement after $point"
        [IO.Directory]::Move($pending,"$scratch\evidence-$point")
        Check ((@(Get-ChildItem -LiteralPath $history -Force).Name -join '|') -ceq $committed) 'unchanged committed history'
        & $manager @options -Action Update | Out-Null
    }
    $fresh=Join-Path $scratch 'first-install'
    Make $fresh
    $first=@{Project=$fresh; HostName='OpenCode'}
    $firstHistory=Join-Path $fresh ".windows-local-ai/.opencode/$id"
    $publishFault=Join-Path $checkout 'tools/fail-published.ps1'
    Reject { & $publishFault @first -Action Install -Apply -WarningAction SilentlyContinue } 'Injected published'
    Check (![IO.Directory]::Exists("$fresh/.opencode/skills/$id")) 'restored absence on first install'
    Check ((Inventory "$firstHistory/pending/stage") -ceq $replacement) 'first install evidence'
    Reject { & $manager @first -Action Install -Apply } 'interrupted'
    [IO.Directory]::Move($firstHistory,"$scratch\first-install-evidence")
    & $manager @first -Action Install -Apply | Out-Null
    & $manager @first -Action Doctor | Out-Null
    $removal=(& $manager @first -Action Rollback -Apply) -join "`n"
    Check ($removal -match 'Rollback destination fingerprint: absent' -and $removal -match 'Removal verified' -and ![IO.Directory]::Exists("$fresh/.opencode/skills/$id")) 'rollback to absence'
    Reject { & $manager @first -Action Doctor } 'not installed'
    & $manager @options -Action Update -Apply -ExpectedPlan $updateId | Out-Null
    & $manager @options -Action Doctor | Out-Null
    $plan=(& $manager @options -Action Rollback) -join "`n"
    $rollbackId=PlanId $plan
    Check ($plan -cmatch "Rollback files: SKILL\.md, references/proof\.md`n" -and $plan -match 'will differ from checkout' -and $plan -notmatch 'PRIVATE-FIXTURE') 'rollback compares against backup'
    $latest=Get-ChildItem -LiteralPath $history | Sort-Object Name | Select-Object -Last 1
    $originalHash=$committed.Substring(9)
    $updatedHash=$latest.Name.Substring(9)
    Check ($plan.Contains("Rollback destination fingerprint: $originalHash") -and $plan.Contains("A second rollback reverses this change and returns to: $updatedHash")) 'rollback direction and reversal'
    $priorResource=Join-Path $latest.FullName "before/$resource"
    [IO.File]::Move($priorResource,$savedResource)
    Reject { & $manager @options -Action Rollback -Apply -ExpectedPlan $rollbackId } 'Backup 00000002: Missing: references/proof\.md'
    Check ((Inventory $target) -ceq $replacement -and @(Get-ChildItem -LiteralPath $history -Force).Count -eq 2) 'incomplete rollback blocked before moves'
    [IO.File]::Move($savedResource,$priorResource)
    & $manager @options -Action Doctor | Out-Null
    $restored=(& $manager @options -Action Rollback -Apply -ExpectedPlan $rollbackId) -join "`n"
    Check ($restored.Contains("PASS: verified $target = $originalHash;") -and $restored -match 'Restoration verified.*checkout drift.*-Action Doctor.*matching trusted checkout') 'verified rollback guidance'
    Check ((Inventory $target) -ceq $originalBytes) 'all rollback bytes'
    Reject { & $manager @options -Action Doctor } 'Installation intact: matches verified history.*differs from checkout: SKILL\.md, references/proof\.md.*second rollback reverses the restoration'
    $report=(& pwsh -NoProfile -File $manager -Project $project -HostName OpenCode -Action Doctor -Apply 2>&1) -join "`n"
    Check ($LASTEXITCODE -ne 0 -and $report.Contains("Installed: $originalHash;") -and $report -notmatch 'PASS:|PRIVATE-FIXTURE') 'Doctor exits nonzero on drift'
    Check ((Inventory $target) -ceq $originalBytes -and @(Get-ChildItem -LiteralPath $history -Force).Count -eq 3) 'drift check remains read-only'
    $matching=(& "$baseline/tools/manage-project.ps1" @options -Action Doctor) -join "`n"
    Check ($matching.Contains("Installed: $originalHash;") -and $matching -match 'PASS: managed files match checkout') 'matching checkout verifies restored copy'
    $reversed=(& $manager @options -Action Rollback -Apply) -join "`n"
    Reject { & $manager @options -Action Rollback -Apply -ExpectedPlan $rollbackId } 'Stale'
    Check ($reversed.Contains("PASS: verified $target = $updatedHash;") -and $reversed -match 'Run -Action Doctor from this checkout' -and (Inventory $target) -ceq $replacement) 'second rollback restores updated bytes'
    & $manager @options -Action Doctor | Out-Null
    & $manager @options -Action Rollback -Apply | Out-Null
    $removeId=PlanId ((& $manager @options -Action Uninstall) -join "`n")
    Check ([IO.File]::Exists($entry)) 'uninstall preview'
    & $manager @options -Action Uninstall -Apply -ExpectedPlan $removeId | Out-Null
    Check (![IO.Directory]::Exists($target)) 'uninstalled'
    & $manager @options -Action Rollback -Apply | Out-Null
    Check ((Get-FileHash -LiteralPath $entry).Hash -eq $old) 'undo uninstall'
    Check ([IO.File]::ReadAllText($other).Equals('keep')) 'unrelated sibling'
    $record=Get-ChildItem -LiteralPath $history | Sort-Object Name | Select-Object -Index 1
    [IO.File]::AppendAllText((Join-Path $record.FullName 'before/SKILL.md'),'tampered')
    Reject { & $manager @options -Action Doctor } 'Invalid backup'
    Reject { & $manager @options -Action Rollback -Apply } 'Invalid backup'
    foreach ($pair in @{'Claude'='.claude';'Copilot'='.github';'Codex'='.agents'}.GetEnumerator()) {
        $folder=Join-Path $scratch $pair.Key
        Make $folder
        foreach ($name in $SkillFiles.Keys) {
            $params=@{Project=$folder; HostName=$pair.Key; Skill=$name}
            $copy=Join-Path $folder "$($pair.Value)/skills/$name"
            Make (Split-Path $copy)
            Copy-Item -LiteralPath (Join-Path $checkout "$skills/$name") -Destination $copy -Recurse
            Reject { & $manager @params -Action Install -Apply } 'Unmanaged'
            [IO.Directory]::Delete($copy,$true)
            & $manager @params -Action Install -Apply | Out-Null
            & $manager @params -Action Doctor | Out-Null
            Check ([IO.File]::Exists("$copy/SKILL.md")) "host mapping $copy"
            & $manager @params -Action Rollback -Apply | Out-Null
            Check (![IO.Directory]::Exists($copy)) 'undo first install'
        }
    }
    "PASS: $cases project manager checks in disposable directories"
} finally {
    if ([IO.Directory]::Exists($scratch)) { [IO.Directory]::Delete($scratch,$true) }
}
