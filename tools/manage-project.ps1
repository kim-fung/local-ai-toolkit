#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param(
    [Parameter(Mandatory)][ValidateSet('Install','Doctor','Update','Rollback','Uninstall')][string]$Action,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][ValidateSet('OpenCode','Copilot','Claude','Codex')][string]$HostName,
    [string]$Skill='local-ai-toolkit',
    [switch]$Apply,
    [string]$ExpectedPlan
)
$ErrorActionPreference='Stop'
$boundPlan=$PSBoundParameters.ContainsKey('ExpectedPlan')
if ($boundPlan -and (!$Apply -or $Action -eq 'Doctor' -or $ExpectedPlan -cnotmatch '\A[A-F0-9]{64}\z')) {
    throw 'Use -ExpectedPlan only with -Apply on a change. Copy the exact 64-character Plan ID from the preview.'
}
. "$PSScriptRoot/collection.ps1"
. "$PSScriptRoot/integration.ps1"
$roots=@{OpenCode='.opencode'; Copilot='.github'; Claude='.claude'; Codex='.agents'}
if ($Skill -cnotin $SkillFiles.Keys -or !$SkillFiles.Contains($Skill)) { throw 'Unknown skill ID' }
$files=$SkillFiles[$Skill]

# Check each component before descending, including dangling reparse points.
function Test-Directory([string]$Path) {
    $parent=[IO.Path]::GetDirectoryName($Path)
    if ($parent -and !(Test-Directory $parent)) { return $false }
    try { $attributes=[IO.File]::GetAttributes($Path) }
    catch [IO.FileNotFoundException],[IO.DirectoryNotFoundException] { return $false }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked directory: $Path" }
    if (!($attributes -band [IO.FileAttributes]::Directory)) { throw "Expected directory: $Path" }
    return $true
}

function Get-InventoryDigest([string[]]$Names,[hashtable]$Hashes) {
    $lines=foreach ($name in $Names) { "$name=$($Hashes[$name])" }
    $bytes=[Text.Encoding]::UTF8.GetBytes($lines -join "`n")
    $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','') }
    finally { $sha.Dispose() }
}

function Get-Fingerprint([string]$Folder,[string]$Label='Payload',[hashtable]$Hashes,[string]$Recorded) {
    if (!(Test-Directory $Folder)) { return 'absent' }
    # Only existing, recorded trees can have the exact historical pre-notice layout.
    # A single missing legal file, a new checkout or an unrecorded folder never qualifies.
    $legacy=$Recorded -cmatch '^[A-F0-9]{64}$' -and !@(Get-ChildItem -LiteralPath $Folder -Force | Where-Object Name -in $LegalFiles).Count
    $names=if ($legacy) { $files | Where-Object { $_ -cnotin $LegalFiles } } else { $files }
    try { Assert-Payload $Folder $names }
    catch { throw "${Label}: $($_.Exception.Message) Review the allowlist and preserve existing files." }
    if ($null -eq $Hashes) { $Hashes=@{} }
    foreach ($file in $names) {
        $path=Join-Path $Folder $file
        if ((Get-Item -Force -LiteralPath $path).LinkType) { throw "${Label}: Linked file: $file" }
        $Hashes[$file]=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    }
    $digest=Get-InventoryDigest $names $Hashes
    if ($legacy -and $digest -cne $Recorded) { throw "${Label}: Missing legal files or changed legacy payload. Preserve existing files." }
    $digest
}

function Get-Differences([hashtable]$Left,[hashtable]$Right) {
    ($files | Where-Object { $Left[$_] -cne $Right[$_] }) -join ', '
}

function Get-NormalPath([string]$Path) {
    if ($Path -match '^~[\\/]') { $Path=$HOME+$Path.Substring(1) }
    [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path,$PWD.ProviderPath))
}

if (!$IsWindows -or $PWD.Provider.Name -ne 'FileSystem' -or !$Project.Trim() -or
    $Project -match '^[\\/]|^[a-z]:(?![\\/])|(?:^|[\\/])\.{2,}(?:[\\/]|$)|[~]|[^\\/][. ](?:[\\/]|$)' -or
    ($Project -replace '^[a-z]:','') -match ':') { throw 'Use a local Windows project path without traversal or aliases' }
$base=Get-NormalPath $Project
if ($base -notmatch '^[a-z]:\\.+' -or [IO.DriveInfo]::new($base.Substring(0,3)).DriveType -ne 'Fixed' -or
    $base -match '~|[. ](\\|$)') { throw 'Choose an existing local project without aliases' }

# Profile and app-data roots can contain ordinary projects and temporary workspaces.
foreach ($path in $HOME,$env:USERPROFILE,$env:APPDATA,$env:LOCALAPPDATA,$env:ProgramData,$env:SystemRoot,$env:ProgramFiles) {
    if ($path -and $base -eq (Get-NormalPath $path)) { throw "Protected global root: $base" }
}
if ($base -match '\\(\.opencode|\.agents|\.claude|\.github|\.copilot|\.codex|\.local-ai-toolkit|\.[^\\]+-local-ai)(\\|$)') {
    throw "Protected host or manager directory: $base"
}
$scope=$roots[$HostName]
$target=Join-Path $base "$scope/skills/$Skill"
$history=Join-Path $base ".local-ai-toolkit/$scope/$Skill"
$configTrees=@("$HOME\.config",$env:XDG_CONFIG_HOME,$env:OPENCODE_CONFIG_DIR,$env:CLAUDE_CONFIG_DIR,$env:CODEX_HOME,$env:COPILOT_HOME)
if ($env:USERPROFILE) { $configTrees+="$env:USERPROFILE\.config" }
foreach ($path in $configTrees) {
    if (!$path) { continue }
    $protected=Get-NormalPath $path
    $prefix=$protected.TrimEnd('\')+'\'
    foreach ($folder in $base,$target,$history) {
        if ($folder -eq $protected -or $folder.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
            ($folder -ne $base -and $protected.StartsWith("$folder\",[StringComparison]::OrdinalIgnoreCase))) {
            throw "Protected configuration tree: $protected"
        }
    }
}
if (!(Test-Directory $base)) { throw 'Choose an existing local project' }

$package=Join-Path (Split-Path $PSScriptRoot) $PluginRoot
if ($base -eq $package -or $base.StartsWith("$package\",[StringComparison]::OrdinalIgnoreCase)) { throw 'Choose a project outside the source package' }
$source=Join-Path $package "skills/$Skill"
$checkoutHashes=@{}
$reviewed=Get-Fingerprint $source 'Checkout' $checkoutHashes
if ($reviewed -eq 'absent') { throw "Missing checkout source: $PluginRoot/skills/$Skill. Verify the trusted checkout." }
Assert-LegalFiles (Split-Path $PSScriptRoot) $source
if ($Action -eq 'Doctor') { 'Doctor: read-only project check.' }
elseif (!$Apply) { 'Dry run: no files will be changed.' }
"$Action $target"
"Checkout: $source (SHA256 inventory $reviewed)"
foreach ($root in $roots.Values) {
    $candidate=Join-Path $base "$root/skills/$Skill"
    if ((Test-Directory $candidate) -and $candidate -ne $target) { throw "Duplicate or conflicting project copy: $candidate" }
}

# Each numbered directory names the resulting inventory and holds the prior
# installation. No project-controlled strings are interpreted as payload paths.
$current='absent'
$count=0
$records=@()
if (Test-Directory $history) {
    $records=@(Get-ChildItem -LiteralPath $history -Force | Sort-Object Name)
    if (!$records.Count) { throw "Empty manager history: $history" }
    foreach ($record in $records) {
        $number='{0:D8}' -f (++$count)
        if ($record.Name -cnotmatch "\A$number-(absent|[0-9A-F]{64})\z" -or !(Test-Directory $record.FullName)) {
            throw "Unknown or interrupted manager state: $($record.FullName)"
        }
        $result=$Matches[1]
        $previous=$current
        $backup=Join-Path $record.FullName 'before'
        $backupHashes=@{}
        if (@(Get-ChildItem -LiteralPath $record.FullName -Force | Where-Object Name -CNE 'before').Count -or
            (Get-Fingerprint $backup "Backup $number" $backupHashes $previous) -cne $previous -or $result -ceq $previous) { throw "Invalid backup or history: $($record.FullName)" }
        $current=$result
    }
}
$installedHashes=@{}
$actual=Get-Fingerprint $target 'Installation' $installedHashes $current
if ($actual -cne $current) {
    if ($current -eq 'absent') { throw 'Unmanaged installation. Preserve and review the existing folder before installing.' }
    if ($actual -eq 'absent') { throw "Missing managed installation: $scope/skills/$Skill. Restore the matching target and history from a trusted backup." }
    $diff=Get-Differences $installedHashes $checkoutHashes
    if (!$diff) { $diff='none; checkout also differs from recorded state' }
    throw "Edited installation. Differences from checkout: $diff. Preserve local changes and recover the recorded copy before updating."
}
"Installed: $current; history: $history ($count changes)"
if ($Action -in 'Doctor','Install' -and $current -ne 'absent' -and $current -cne $reviewed) {
    $drift="Managed copy differs from checkout: $(Get-Differences $installedHashes $checkoutHashes). Review the checkout and preview -Action Update without -Apply only if you want its files. With ./lait use agents update and the same project and host."
    if ($Action -eq 'Doctor') {
        throw "Installation intact: matches verified history. $drift After an intentional rollback, run Doctor from the matching trusted checkout. A second rollback reverses the restoration."
    }
    throw "Already managed. $drift"
}
$next=$reviewed
$inputFolder=$source
$restoreLegacy=$false
switch ($Action) {
    Doctor {
        if ($current -eq 'absent') { throw 'Skill is not installed. Preview -Action Install without -Apply. With ./lait use agents install and the same project and host.' }
        "PASS: managed files match checkout ($($files.Count) files). Check active host origin separately; see docs/install.md."
        return
    }
    Update { if ($current -eq 'absent') { throw 'Install first' } }
    Uninstall {
        if ($current -eq 'absent') { throw 'Nothing installed' }
        $next='absent'
    }
    Rollback {
        if (!$count) { throw 'No history to roll back' }
        $next=$previous
        $inputFolder=$backup
        if ($next -ne 'absent' -and !$backupHashes.ContainsKey('LICENSE')) {
            $restoreLegacy=$true
            foreach ($legal in $LegalFiles) { $backupHashes[$legal]=$checkoutHashes[$legal] }
            $next=Get-InventoryDigest $files $backupHashes
            'Pre-notice backup: restore the recorded source with the current MIT license and notice. Original backup remains intact.'
        }
        "Rollback destination fingerprint: $next"
        "A second rollback reverses this change and returns to: $current"
        if ($next -eq 'absent') { 'Rollback will remove the installed copy.' }
        elseif ($next -cne $reviewed) { "Restored files will differ from checkout: $(Get-Differences $backupHashes $checkoutHashes)" }
    }
}
# Validated record names commit to every prior inventory, including rollback inputs.
$recordNames=($records | ForEach-Object Name) -join ','
$planId=Get-ChangeId (ConvertTo-Json -Compress -InputObject @(
    'lait-managed-1',$Action.ToLowerInvariant(),$scope,$target,$Skill,$actual,$recordNames,$reviewed,$next
))
if ($boundPlan -and $ExpectedPlan -cne $planId) {
    throw 'Stale or incorrect plan. No files changed. Preview again without -Apply or -ExpectedPlan, review the paths and files, then use the new Plan ID.'
}
"Plan ID: $planId"
if ($next -ceq $current) { 'Already matches; no changes.'; return }
$nextHashes=if ($Action -eq 'Rollback') { $backupHashes } elseif ($next -eq 'absent') { @{} } else { $checkoutHashes }
"$Action files: $(Get-Differences $installedHashes $nextHashes)"
$destination=Join-Path $history ('{0:D8}-{1}' -f ($count+1),$next)
"Record change in $destination"
if ($current -ne 'absent') { "Move existing installation to $destination\before" }
if ($next -ne 'absent') { "Copy $inputFolder to $target and verify $next" }
if (!$Apply) { 'Review the files and paths. Only if trusted, repeat with -Apply -ExpectedPlan ID (./lait: --apply --expected-plan ID). Replace ID with the Plan ID above. -Apply alone is unbound.'; return }

$pending=Join-Path $history 'pending'
$stage=Join-Path $pending 'stage'
$saved=Join-Path $pending 'before'
[IO.Directory]::CreateDirectory($history) | Out-Null
$busy=Join-Path $history 'busy'
$lock=[IO.File]::Open($busy,'CreateNew','Write','None')
$moved=$published=$false
try {
    if ((Test-Directory $pending) -or @(Get-ChildItem -LiteralPath $history -Force).Count -ne ($count+1)) { throw 'History changed; inspect before retrying' }
    [IO.Directory]::CreateDirectory($pending) | Out-Null
    if ($next -ne 'absent') {
        foreach ($file in $files) {
            $out=Join-Path $stage $file
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out)) | Out-Null
            $origin=if ($restoreLegacy -and $file -cin $LegalFiles) { $source } else { $inputFolder }
            [IO.File]::Copy((Join-Path $origin $file),$out,$false)
        }
        if ((Get-Fingerprint $stage) -cne $next) { throw 'Staged files changed' }
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
    }
    if ((Get-Fingerprint $target -Recorded $current) -cne $current) { throw 'Installation changed during operation' }
    if ($current -ne 'absent') {
        [IO.Directory]::Move($target,$saved)
        $moved=$true
        if ((Get-Fingerprint $saved -Recorded $current) -cne $current) { throw 'Backup verification failed' }
    }
    if ($next -ne 'absent') {
        [IO.Directory]::Move($stage,$target)
        $published=$true
    }
    if ((Get-Fingerprint $target) -cne $next) { throw 'Final verification failed' }
    [IO.Directory]::Move($pending,$destination)
} catch {
    Write-Warning "Change interrupted; inspect $history and $target. Retaining unfinished files."
    if ($published) { [IO.Directory]::Move($target,$stage) }
    if ($moved) { [IO.Directory]::Move($saved,$target) }
    throw
} finally {
    $lock.Dispose()
    [IO.File]::Delete($busy)
}
"PASS: verified $target = $next; recorded $destination"
if ($Action -eq 'Rollback') {
    if ($next -eq 'absent') { 'Removal verified. Doctor will report that the skill is not installed.' }
    elseif ($next -cne $reviewed) { 'Restoration verified. Doctor will report checkout drift here. Run -Action Doctor from the matching trusted checkout.' }
    else { 'Restoration verified. Run -Action Doctor from this checkout.' }
}
