#Requires -Version 7.0
<#
Opt-in. Exercise real installed CLIs against private scratch projects with reviewed local files.
No prompts, plugin installation, configuration writes to user profiles or global changes.
Uses the selected OpenCode server's normal discovery policy, which can include other skills.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Copilot','OpenCode')][string]$Client,
    [string]$Executable,
    [switch]$RunLocal
)
$ErrorActionPreference='Stop'
if (!$RunLocal) { 'BLOCKED: host access requires -RunLocal'; exit 2 }
if (!$Executable) { $Executable = if ($Client -eq 'Copilot') {'copilot'} else {'opencode'} }
$cli = Get-Command $Executable -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (!$cli) { 'BLOCKED: supply a trusted installed CLI path using -Executable'; exit 2 }
. "$PSScriptRoot/collection.ps1"
$repo=Split-Path $PSScriptRoot
Assert-Collection $repo
$manifest=Read-Manifest $repo "$PluginRoot/plugin.json"
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('local-ai-toolkit/discovery ' + [guid]::NewGuid())
$scope=if ($Client -eq 'Copilot') {'.github'} else {'.opencode'}
$project=Join-Path $scratch 'workspace'
$parent=Join-Path $project "$scope/skills"
$empty=Join-Path $scratch 'empty'
$before=[Console]::OutputEncoding
$marker='lait-check-' + [guid]::NewGuid().ToString('N')

function Query([string[]]$Arguments) {
    $out = & $cli.Source @Arguments 2>$null
    if ($LASTEXITCODE -ne 0) { throw "$Client command failed ($LASTEXITCODE); inspect the selected client manually." }
    $out -join "`n"
}
function Get-Catalog([string]$Directory, [string]$Mounted) {
    if ($Client -eq 'OpenCode') {
        if ($Directory -notin $empty,$project) {throw 'Unexpected test location'}
        $loc=[uri]::EscapeDataString($Directory)
        # V2 can return partial catalogs during initial discovery. Never pass a negative
        # control on an empty response: require the disposable project marker first.
        $markerFile=Join-Path $Directory "$scope/skills/$marker/SKILL.md"
        [IO.Directory]::CreateDirectory((Split-Path $markerFile)) | Out-Null
        [IO.File]::WriteAllText($markerFile,"---`nname: $marker`ndescription: Local discovery check only.`n---`nNo actions.`n")
        $timer=[Diagnostics.Stopwatch]::StartNew()
        $stable=0
        $previous=$null
        do {
            $json=Query @('api','get',"/api/skill?location[directory]=$loc") | ConvertFrom-Json -AsHashtable
            if ([IO.Path]::GetFullPath($json.location.directory) -ne $Directory) {throw 'Wrong project location'}
            $rows=$json.data
            $indexed=@($rows | Where-Object { $_.id -ceq $marker -and $_.path -eq $markerFile }).Count -eq 1
            $needed=@(Get-ChildItem -LiteralPath (Split-Path (Split-Path $markerFile)) -Directory | Where-Object Name -in $SkillFiles.Keys).Count
            $visible=@($rows | Where-Object { $_.name -cin $SkillFiles.Keys }).Count
            if ($indexed -and $visible -ge $needed) {
                if ($needed -or $visible) {break}
                # A marker can appear before inherited skills. Require three equal catalogs.
                $snapshot=($rows | ForEach-Object {"$($_.id)|$($_.path)"} | Sort-Object) -join "`n"
                $stable=if ($snapshot -ceq $previous) {$stable+1} else {1}
                $previous=$snapshot
                if ($stable -ge 3) {break}
            } else { $stable=0 }
            $status="$(Split-Path $Directory -Leaf): marker=$indexed visible=$visible needed=$needed stable=$stable elapsed=$($timer.Elapsed.TotalSeconds)"
            Write-Verbose $status
            if ($timer.Elapsed.TotalSeconds -ge 60) {throw "OpenCode discovery timeout: $status"}
            Start-Sleep -Milliseconds 200
        } while ($true)
    } else {
        $opts=@('--no-auto-update','--disable-builtin-mcps','--disable-client-telemetry')
        Push-Location -LiteralPath $Directory
        try {
            if ($Mounted) {
                $opts+=@('--plugin-dir',$Mounted)
                $plugins=Query ($opts+@('plugin','list','--json')) | ConvertFrom-Json -NoEnumerate
                $p=@($plugins | Where-Object { $_.name -ceq $PluginId })
                if ($p.Count -ne 1 -or !$p[0].enabled -or $p[0].source -ne 'external' -or $p[0].version -cne $manifest.version) {throw 'Mounted plugin identity mismatch'}
            }
            $rows=Query ($opts+@('skill','list','--json')) | ConvertFrom-Json -NoEnumerate
        } finally { Pop-Location }
    }
    if ($rows -isnot [array]) {throw 'Unrecognized client response'}
    $rows | Where-Object { $_.name -cin $SkillFiles.Keys }
}
function Close-Project {
    if ($Client -eq 'OpenCode') {
        Query @('api','delete',('/api/debug/location?location[directory]='+[uri]::EscapeDataString($project))) | Out-Null
    }
}
function Assert-Discovery([string]$Directory, [string[]]$Expected, [string]$Mounted='', [string]$MissingReferenceFor='', [switch]$AllGuides) {
    $rows=@(Get-Catalog $Directory $Mounted)
    if ($rows.Count -ne $Expected.Count) {throw "$Client expected $($Expected.Count) matching skills, found $($rows.Count). Check for inherited copies or stale discovery."}
    foreach($id in $Expected) {
        $found=@($rows | Where-Object {$_.name -ceq $id})
        if ($found.Count -ne 1) {throw "Duplicate or missing $id"}
        $entry=$found[0]
        $folder=if ($Mounted) { Join-Path $Mounted "skills/$id" } else { Join-Path $Directory "$scope/skills/$id" }
        $path=Join-Path $folder 'SKILL.md'
        $content=Get-Content -Raw -LiteralPath $path -Encoding utf8
        $description=($content -split "`n")[2].Substring(13).Trim()
        if ($entry.description -cne $description) { throw "Unexpected metadata for $id" }
        if ($Client -eq 'Copilot') {
            $source=if ($Mounted) {'plugin'} else {'project'}
            if (!$entry.enabled -or $entry.source -ne $source -or [IO.Path]::GetFullPath($entry.path) -ne $folder) { throw "Unexpected Copilot source: $id" }
        } else {
            if ($entry.id -cne $id -or [IO.Path]::GetFullPath($entry.path) -ne $path -or
                $entry.content.Trim().Replace("`r",'') -cne ($content -split '---',3)[2].Trim().Replace("`r",'')) {throw "Unexpected OpenCode body: $id"}
            if ($id -ceq $MissingReferenceFor) {continue}
            $references=if($AllGuides){$SkillFiles[$id] | Where-Object {$_ -like 'references/*'}}else{$SkillFiles[$id][1]}
            foreach($ref in $references) {
                $link="/api/fs/read/$scope/skills/$id/${ref}?location[directory]="+[uri]::EscapeDataString($Directory)
                $actual=Query @('api','get',$link)
                if ($actual.Trim().Replace("`r",'') -cne (Get-Content -LiteralPath (Join-Path $folder $ref) -Raw -Encoding utf8).Trim().Replace("`r",'')) {throw "Reference mismatch: $id/$ref"}
            }
        }
    }
}

function Test-ProjectLifecycle {
    $id='local-ai-toolkit'
    $folder=Join-Path $parent $id
    $backup=Join-Path $scratch 'original'
    $entry=Join-Path $folder 'SKILL.md'
    $ref=$SkillFiles[$id][1]
    $resource=Join-Path $folder $ref
    $all=@($SkillFiles.Keys)
    Close-Project
    [IO.Directory]::Move($folder,$backup)
    Copy-Item -LiteralPath $backup -Destination $folder -Recurse
    $text=[IO.File]::ReadAllText($entry) -creplace '(?m)^description: .*$',"description: Local revision $marker."
    [IO.File]::WriteAllText($entry,"$text`nLocal revision $marker.`n")
    [IO.File]::AppendAllText($resource,"`nLocal revision $marker.`n")
    $updatedHash=(Get-FileHash -LiteralPath $resource).Hash
    Assert-Discovery $project $all
    'PASS: revised project skill discovered at the original path.'

    Close-Project
    Copy-Item -LiteralPath (Join-Path $backup $ref) -Destination $resource -Force
    Assert-Payload $folder $SkillFiles[$id]
    if ((Get-FileHash -LiteralPath $resource).Hash -eq $updatedHash) {throw 'Stale reference went undetected'}
    Assert-Discovery $project $all
    'PASS: catalog still lists the revision with a stale reference; local hash differs.'

    Close-Project
    [IO.File]::Move($resource,(Join-Path $scratch 'withheld.md'))
    try { Assert-Payload $folder $SkillFiles[$id]; throw 'Missing reference went undetected' }
    catch { if ($_.Exception.Message -cne "Missing: $ref") {throw} }
    Assert-Discovery $project $all -MissingReferenceFor $id
    'PASS: catalog still lists the revision without its reference; local payload check rejects it.'

    Close-Project
    [IO.Directory]::Move($folder,(Join-Path $scratch 'revised'))
    [IO.Directory]::Move($backup,$folder)
    Assert-Payload $folder $SkillFiles[$id]
    foreach ($file in $SkillFiles[$id]) {
        $source=Join-Path $repo "$PluginRoot/skills/$id/$file"
        if ((Get-FileHash -LiteralPath (Join-Path $folder $file)).Hash -ne (Get-FileHash -LiteralPath $source).Hash) {throw "Rollback mismatch: $file"}
    }
    Assert-Discovery $project $all
    'PASS: original payload restored byte for byte and rediscovered.'

    Close-Project
    $alternate=Join-Path $project ".agents/skills/$id"
    [IO.Directory]::CreateDirectory((Split-Path $alternate)) | Out-Null
    Copy-Item -LiteralPath $folder -Destination $alternate -Recurse
    $otherEntry=Join-Path $alternate 'SKILL.md'
    [IO.File]::WriteAllText($otherEntry,$text)
    Assert-Discovery $project $all
    "PASS: duplicate in .agents/skills; only $scope/skills/$id listed for this ID."
    Close-Project
    [IO.Directory]::Move((Join-Path $project '.agents'),(Join-Path $scratch 'duplicate'))
    Assert-Discovery $project $all
    'PASS: unique original sources after removing the second copy.'
}

$overrides=@{ COPILOT_HOME=(Join-Path $scratch 'profile'); COPILOT_PLUGIN_DIR_ONLY='true'; COPILOT_AUTO_UPDATE='false'; COPILOT_OFFLINE='true'; COPILOT_ALLOW_ALL='false' }
$prior=@{}
$disposalFailed=$false
New-Item -Type Directory -Path $scratch | Out-Null
try {
    [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
    if($Client -eq 'Copilot') {
        foreach($key in $overrides.Keys){$prior[$key]=[Environment]::GetEnvironmentVariable($key);[Environment]::SetEnvironmentVariable($key,$overrides[$key])}
    }
    [IO.Directory]::CreateDirectory($empty) | Out-Null
    [IO.Directory]::CreateDirectory($parent) | Out-Null
    $label=if ($Client -eq 'Copilot') {Query @('--no-auto-update','--version')} else {Query @('--version')}
    if ($label -notmatch '\d+\.\d+\.\d+[-.\d]*') {throw 'Unsupported CLI version response'}
    "$Client $($Matches[0].TrimEnd('.'))"
    Assert-Discovery $empty @()
    $manager=Join-Path $PSScriptRoot 'manage-project.ps1'
    foreach($id in $SkillFiles.Keys) {
        if($IsWindows) {
            & $manager -HostName $Client -Project $project -Skill $id -Action Install -Apply | Out-Null
            & $manager -HostName $Client -Project $project -Skill $id -Action Doctor | Out-Null
        } else {
            Copy-Item -LiteralPath (Join-Path $repo "$PluginRoot/skills/$id") -Destination $parent -Recurse
        }
    }
    Assert-Discovery $project @($SkillFiles.Keys) -AllGuides
    'PASS: empty control and three project skills from expected sources.'
    if ($Client -eq 'Copilot') {
        Assert-Discovery $empty @($SkillFiles.Keys) (Join-Path $repo $PluginRoot)
        Assert-Discovery $empty @()
        'PASS: temporary plugin mount, three enabled skills, unmount.'
    } else { 'PASS: actual entry contents and every supporting guide.' }
    Test-ProjectLifecycle
    Close-Project
    if($IsWindows) {
        foreach($id in $SkillFiles.Keys) {
            & $manager -HostName $Client -Project $project -Skill $id -Action Doctor | Out-Null
            & $manager -HostName $Client -Project $project -Skill $id -Action Uninstall -Apply | Out-Null
        }
        'PASS: managed install, doctor and uninstall in disposable Windows project.'
    } else {
        [IO.Directory]::Move((Join-Path $project $scope),(Join-Path $scratch 'detached'))
    }
    Assert-Discovery $project @()
    'PASS: no matching IDs in the refreshed project after removal. No model prompt submitted.'
} finally {
    if ($Client -eq 'OpenCode') {
        foreach ($path in $empty,$project) {
            try { Query @('api','delete',('/api/debug/location?location[directory]='+[uri]::EscapeDataString($path))) | Out-Null }
            catch { $disposalFailed=$true; Write-Warning 'Could not dispose a temporary OpenCode location.' -WarningAction Continue }
        }
    }
    try { foreach($key in $prior.Keys){[Environment]::SetEnvironmentVariable($key,$prior[$key])} }
    finally {
        try { [Console]::OutputEncoding=$before }
        finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
    }
}
if ($disposalFailed) {throw 'Temporary OpenCode location cleanup failed.'}
