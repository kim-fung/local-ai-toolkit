#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param(
    [Parameter(Mandatory)][ValidateSet('Install','Doctor','Update','Rollback','Uninstall')][string]$Action,
    [Parameter(Mandatory)][string]$Project,
    [Parameter(Mandatory)][ValidateSet('OpenCode','Copilot','Claude','Codex')][string]$HostName,
    [string]$Skill='windows-local-ai',
    [switch]$Apply
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/collection.ps1"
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

function Get-Fingerprint([string]$Folder) {
    if (!(Test-Directory $Folder)) { return 'absent' }
    Assert-Payload $Folder $files
    $lines=foreach ($file in $files) {
        $path=Join-Path $Folder $file
        if ((Get-Item -Force -LiteralPath $path).LinkType) { throw "Linked file: $path" }
        "$file=$((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash)"
    }
    $bytes=[Text.Encoding]::UTF8.GetBytes($lines -join "`n")
    $sha=[Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','') }
    finally { $sha.Dispose() }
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
if ($base -match '\\(\.opencode|\.agents|\.claude|\.github|\.copilot|\.codex|\.windows-local-ai)(\\|$)') {
    throw "Protected host or manager directory: $base"
}
$scope=$roots[$HostName]
$target=Join-Path $base "$scope/skills/$Skill"
$history=Join-Path $base ".windows-local-ai/$scope/$Skill"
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
$reviewed=Get-Fingerprint $source
if ($reviewed -eq 'absent') { throw 'Missing checkout source' }
"$Action $target from $source (SHA256 inventory $reviewed)"
foreach ($root in $roots.Values) {
    $candidate=Join-Path $base "$root/skills/$Skill"
    if ((Test-Directory $candidate) -and $candidate -ne $target) { throw "Duplicate or conflicting project copy: $candidate" }
}

# Each numbered directory names the resulting inventory and holds the prior
# installation. No project-controlled strings are interpreted as payload paths.
$current='absent'
$count=0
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
        if (@(Get-ChildItem -LiteralPath $record.FullName -Force | Where-Object Name -CNE 'before').Count -or
            (Get-Fingerprint $backup) -cne $previous -or $result -ceq $previous) { throw "Invalid backup or history: $($record.FullName)" }
        $current=$result
    }
}
$actual=Get-Fingerprint $target
if ($actual -cne $current) { throw "Unmanaged, missing or edited installation: $target. Preserve local changes." }
"Installed: $current; history: $history ($count changes)"
$next=$reviewed
$inputFolder=$source
switch ($Action) {
    Doctor {
        if ($current -eq 'absent') { throw 'Skill is not installed' }
        if ($current -cne $reviewed) { throw 'Managed copy differs from checkout; review Update' }
        'PASS: managed files match checkout. Check active host origin separately.'
        return
    }
    Install { if ($current -ne 'absent' -and $current -cne $reviewed) { throw 'Already managed; review Update' } }
    Update { if ($current -eq 'absent') { throw 'Install first' } }
    Uninstall {
        if ($current -eq 'absent') { throw 'Nothing installed' }
        $next='absent'
    }
    Rollback {
        if (!$count) { throw 'No history to roll back' }
        $next=$previous
        $inputFolder=$backup
    }
}
if ($next -ceq $current) { 'Already matches; no changes.'; return }
$destination=Join-Path $history ('{0:D8}-{1}' -f ($count+1),$next)
"Record change in $destination"
if ($current -ne 'absent') { "Move existing installation to $destination\before" }
if ($next -ne 'absent') { "Copy $inputFolder to $target and verify $next" }
if (!$Apply) { 'Dry run; repeat with -Apply to commit this change.'; return }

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
            [IO.File]::Copy((Join-Path $inputFolder $file),$out,$false)
        }
        if ((Get-Fingerprint $stage) -cne $next) { throw 'Staged files changed' }
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
    }
    if ((Get-Fingerprint $target) -cne $current) { throw 'Installation changed during operation' }
    if ($current -ne 'absent') {
        [IO.Directory]::Move($target,$saved)
        $moved=$true
        if ((Get-Fingerprint $saved) -cne $current) { throw 'Backup verification failed' }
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
