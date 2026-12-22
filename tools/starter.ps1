#Requires -Version 7.0
# Called only after literal option validation in lait.ps1. All sources are local.
function Get-StarterPath([string]$Path, [switch]$AllowMissing) {
    if ($PWD.Provider.Name -ne 'FileSystem' -or !$Path.Trim() -or
        $Path -match '[\x00-\x1f*?<>"|~]|(^|[\\/])\.\.([\\/]|$)|^[\\/]{2}|^[a-z]:(?![\\/])' -or
        ($Path -replace '^[a-z]:','') -match ':' -or ($IsWindows -and $Path -match '^[\\/]')) {
        throw 'Use a plain local path without traversal or aliases. For an existing sibling, use its full path, for example C:\work\Reader.'
    }
    $path=[IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path,$PWD.ProviderPath))
    $root=[IO.Path]::GetPathRoot($path)
    if ($root -eq $path -or ($IsWindows -and [IO.DriveInfo]::new($root).DriveType -ne 'Fixed')) { throw 'Choose a folder below a fixed local root.' }
    foreach ($globalPath in $HOME,$env:LOCALAPPDATA,$env:APPDATA,$env:ProgramData,$env:SystemRoot,$env:ProgramFiles) {
        if ($globalPath -and $path -eq $globalPath) { throw 'Protected global folder.' }
    }
    $at=$root
    foreach ($part in $path.Substring($root.Length).Split([IO.Path]::DirectorySeparatorChar)) {
        if ($part -match '[. ]$|^(con|prn|aux|nul|com\d|lpt\d)(\.|$)|^\.(git|config|agents|opencode|claude|github|codex|windows-local-ai)$') { throw 'Protected or ambiguous path.' }
        $at=[IO.Path]::Combine($at,$part)
        $dir=[IO.DirectoryInfo]::new($at)
        if ($dir.LinkTarget -or ($dir.Exists -and ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint))) { throw 'Linked project path.' }
        if (!$dir.Exists -and !($AllowMissing -and $at -eq $path -and ![IO.File]::Exists($at))) { throw 'Missing directory or file in project path.' }
    }
    $path
}

function Get-StarterFiles([string]$Framework) {
    $repo=Split-Path $PSScriptRoot
    $root=Join-Path $repo 'templates'
    $inputs=Get-Content -LiteralPath "$root/inputs.json" -Raw | ConvertFrom-Json -AsHashtable
    if (!$inputs.Contains($Framework)) { throw 'No starter manifest for this framework.' }
    $directory=Get-StarterPath "$root/$Framework"
    $plan=[ordered]@{}
    foreach ($name in $inputs[$Framework]) {
        if ($name -cnotmatch '\A[.a-zA-Z0-9_-]+(?:/[.a-zA-Z0-9_-]+)*\z' -or $name -match '(^|/)\.{1,2}(/|$)|\.(exe|dll|nupkg|gguf|onnx|zip)$' -or $plan.Contains($name)) { throw 'Invalid starter inventory.' }
        $file=Join-Path $directory $name
        if ($name.Contains('/')) { $null=Get-StarterPath (Split-Path $file) }
        $plan[$name]=$file
    }
    foreach ($name in 'README.md','build.ps1','run.ps1','test.ps1','capability.txt') {
        if (!$plan.Contains($name)) { throw "Missing template input: $name" }
    }
    # Shared files come from the checkout, never a per-framework copy.
    $plan.Add('lait.ps1',"$PSScriptRoot/project-entry.ps1")
    $plan.Add('winai.ps1',"$PSScriptRoot/project-entry.ps1")
    $plan.Add('LICENSE',"$repo/LICENSE")
    $plan.Add('NOTICE.md',"$repo/NOTICE.md")
    foreach ($name in $plan.Keys) {
        $info=Get-Item -Force -LiteralPath $plan[$name]
        if ($info.PSIsContainer -or $info.LinkType -or $info.Length -gt 1MB -or $info.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Invalid template input: $name" }
    }
    $plan
}

function Get-StarterVersion {
    # Read only the checkout launcher, never run the project's --version.
    $source=[IO.File]::ReadAllText("$PSScriptRoot/project-entry.ps1")
    if ($source -cnotmatch "'lait starter (\d+\.\d+\.\d+(?:-(?:preview|beta)\.\d+)?)'; exit 0") { throw 'Missing checkout starter version.' }
    $Matches[1]
}

function Assert-Starter([string]$Project) {
    $marker=Get-Item -Force -LiteralPath "$Project/winai-project.json"
    if ($marker.PSIsContainer -or $marker.LinkType -or $marker.Length -gt 2048) { throw 'Invalid starter marker.' }
    $meta=Get-Content -Raw -LiteralPath $marker.FullName | ConvertFrom-Json
    if ($meta.format -cne 'winai-1' -or $meta.framework -isnot [string] -or $meta.capability -isnot [string] -or
        $meta.framework -cnotin $supported.Keys -or $meta.capability -cnotin $supported[$meta.framework]) { throw 'Unknown starter type.' }
    $plan=Get-StarterFiles $meta.framework
    $version=Get-StarterVersion
    $recovery='Keep the original. Generate the same starter in a new folder and compare before carrying changes over, or review and use the original local scripts.'
    $different=@()
    $legacy=$null
    foreach ($name in $plan.Keys) {
        $path=Join-Path $Project $name
        if ($name.Contains('/')) { $null=Get-StarterPath (Split-Path $path) }
        if (!(Test-Path -LiteralPath $path)) { $different+="$name (missing)"; continue }
        $file=Get-Item -LiteralPath $path -Force
        if ($file.LinkType -or $file.PSIsContainer -or $file.Length -gt 1MB -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Invalid project input: $name" }
        if ($name -eq 'capability.txt') {
            if ([IO.File]::ReadAllText($path).Trim() -cne $meta.capability) { throw "Changed capability. $recovery" }
            continue
        }
        $hash=(Get-FileHash -LiteralPath $path).Hash
        if ($hash -cne (Get-FileHash -LiteralPath $plan[$name]).Hash) {
            $different+=$name
            if ($name -eq 'winai.ps1') {
                # Historical project-entry.ps1 bytes identify drift only, never an execution exception.
                $legacy=@{
                    '230DFA2F3C255F7080B61C5215A61CA51496B00ACD7A5B67691E1834B14992B1'='1.0.0-beta.1'
                    '1D0CDADC6BA3C51F8156164F7EC91A97D442C4BABC48139DADBCD88BE59EDEB9'='0.99.0-preview.1'
                    'CE73A1ED37F3370BD2265708D598CA12B200C9264EE6805F783410D731FD62E9'='0.89.0-preview.1'
                    'E5853A39964BF2F5647082AA992B0C07F2FBFA556FF16077FED90232819296B4'='0.79.0-preview.1'
                    'F366B76419D632B8AF95699928F6642E02E90D81C24DA8B84A49B9F773D8353F'='0.69.0-preview.1'
                    '10C73018C995B6E7F87B2B41D7445436D15022600F329484DF81B88ECB86DBCE'='0.59.0-preview.1'
                    '7AA7B740A7A900F5148810D016F78767260434FD70B31323580FD96AA49B1F8C'='0.49.0-preview.1'
                    '3E481A5C156FE3094366D491593053B7CDBFB3DBD1A9F778FD9741C9832CD139'='0.39.0-preview.3'
                    '6EED5F4A55F7078548254BA8B9FB94E1F506082ED56E054D27A0F43A954FE8D3'='0.39.0-preview.2'
                    '8E785B86EBDACA1061353E956E02D0C60B2FD31819AF230DEA5303E27DA4FDE5'='0.39.0-preview.1'
                    '3907DDD737209988D9194162EF9D00B340BD3B450F1FC84C82475D43C1603B10'='0.33.0-preview.2'
                    'A3B56BF1A1482CD7843AF6176F0071B1935498C856A35C150B7E5D97B9B496B7'='0.33.0-preview.1'
                }[$hash]
            }
        }
    }
    if ($legacy -ceq $version) {
        throw "Starter launcher drift: pre-rename ./winai starter and checkout both report $version. Differences: $($different -join ', '). No automatic upgrade. $recovery"
    }
    if ($legacy) {
        throw "Starter version drift: launcher $legacy, checkout $version. Differences: $($different -join ', '). Other differences may be template changes or edits. $recovery"
    }
    if ($different.Count) { throw "Starter changed: $($different -join ', '). Possible edits or template drift since generation. $recovery" }
    if ($meta.generatorVersion -isnot [string] -or $meta.generatorVersion -cne $version) {
        throw "Missing or mismatched generatorVersion in winai-project.json (checkout $version). $recovery"
    }
    $meta
}

function Write-Starter([string]$Target, [string]$Framework, [string]$Capability) {
    $existing=[IO.Directory]::Exists($Target)
    if ($existing -and (Get-ChildItem -LiteralPath $Target -Force)) { throw 'Destination must be new or empty.' }
    $plan=Get-StarterFiles $Framework
    $stage=Join-Path (Split-Path $Target) ('.winai-stage-'+[guid]::NewGuid().ToString('N'))
    $moved=0
    $null=New-Item -ItemType Directory -Path $stage
    try {
        foreach ($name in $plan.Keys) {
            $out=Join-Path $stage $name
            [void][IO.Directory]::CreateDirectory((Split-Path $out))
            if ($name -eq 'capability.txt') { [IO.File]::WriteAllText($out,"$Capability`n") }
            else { [IO.File]::Copy($plan[$name],$out,$false) }
        }
        [ordered]@{format='winai-1';framework=$Framework;capability=$Capability;generatorVersion=Get-StarterVersion} | ConvertTo-Json | Set-Content -LiteralPath "$stage/winai-project.json" -Encoding utf8NoBOM
        $null=Assert-Starter $stage
        if (!$existing) { [IO.Directory]::Move($stage,$Target) }
        else {
            # Keep the existing empty directory and its ACLs. Never replace a collision.
            $null=Get-StarterPath $Target
            if (Get-ChildItem -LiteralPath $Target -Force) { throw 'Destination changed.' }
            # Publish the marker last. After a move, that file belongs to the user.
            foreach ($item in (Get-ChildItem -LiteralPath $stage -Force | Sort-Object { $_.Name -eq 'winai-project.json' })) {
                $dest=Join-Path $Target $item.Name
                if ($item.PSIsContainer) { [IO.Directory]::Move($item.FullName,$dest) }
                else { [IO.File]::Move($item.FullName,$dest) }
                $moved++
            }
        }
    } catch {
        if ($moved) { throw "Partial creation: $moved entries left intact. Inspect the destination before retrying. $($_.Exception.Message)" }
        throw
    } finally {
        if ([IO.Directory]::Exists($stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
    "Created $Framework $Capability in $Target. Review README.md. No dependencies, skills or models installed."
}

function Invoke-Starter {
    param([string]$Action,[string]$Capability,[string]$Framework='winui',[string]$Destination,
          [string]$Project,[string]$Feed,[switch]$Apply,[switch]$RunLocal,[switch]$Smoke)
    $supported=@{winui=@('knowledge','search','chat','vision','ocr');dotnet=@('chat','vision','knowledge','search');electron=@('chat','search')}
    if ($Action -eq 'export') {
        if (!$Destination.EndsWith('.json',[StringComparison]::OrdinalIgnoreCase)) { Reject-Usage 'Choose a new .json file' }
        if (!$Apply) { 'Dry run: write a blank review report to a new JSON file with --apply. No logs or data collected.'; return }
        $file=Get-StarterPath $Destination -AllowMissing
        $text=[ordered]@{schema='winai-report-1';status='unverified';targetGroup='';operation='';runtime='';modelRevision='';observations=@();unresolved=@();fallback='';shareApproved=$false} | ConvertTo-Json
        $writer=[IO.File]::Open($file,'CreateNew','Write','None')
        try { $bytes=[Text.Encoding]::UTF8.GetBytes($text); $writer.Write($bytes,0,$bytes.Length) } finally { $writer.Dispose() }
        'Created a blank report. Record redacted aggregates only; review before sharing.'
        return
    }
    if ($Action -in 'new','add') {
        if (!$Capability) {
            if ($Apply -or $Action -eq 'add') { Reject-Usage 'Specify a capability before applying' }
            'Choose a starter: knowledge, search, chat, vision, ocr. Frameworks: winui, dotnet, electron.'
            try { $Capability=Read-Host 'Capability (Enter to exit)' } catch { 'Use ./lait new knowledge --framework winui'; return }
            if (!$Capability) { return }
        }
        $Capability=$Capability.ToLowerInvariant(); $Framework=$Framework.ToLowerInvariant()
        if ($Framework -notin $supported.Keys -or $Capability -notin $supported[$Framework]) { Reject-Usage 'Unsupported starter pairing. See docs/starters.md' }
        if ($Action -eq 'add') {
            # A nested C# starter can be picked up by the enclosing project's default build glob.
            if ($Project -match '(^|[\\/])\.{1,2}[\\/]*$') { Reject-Usage 'Name the existing project directory explicitly' }
            $Destination=$Project.TrimEnd('/','\')+"-winai-$Capability"
        }
        if (!$Destination) { $Destination=Join-Path (Split-Path (Split-Path $PSScriptRoot)) "WinAI-$Capability" }
        if (!$Apply) { "Dry run: create $Framework $Capability source in $Destination. No existing files will be replaced. Review the template and repeat with --apply."; return }
        if ($Action -eq 'add') { $null=Get-StarterPath $Project }
        $target=Get-StarterPath $Destination -AllowMissing
        $repo=Split-Path $PSScriptRoot
        if ($target -eq $repo -or $target.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Choose a destination outside this checkout.' }
        Write-Starter $target $Framework $Capability
        return
    }
    if ($Action -eq 'build' -and !$Apply) { 'Dry run: build reviewed starter with --apply. WinUI requires --feed PATH.'; return }
    if ($Action -eq 'run' -and !$RunLocal) { 'Dry run: launch a trusted generated project with --run-local. Add --smoke for an automated check.'; return }
    $folder=Get-StarterPath $Project
    $meta=Assert-Starter $folder
    if ($Action -eq 'validate') { "Matched $($meta.framework) $($meta.capability) starter inputs. Extra files, dependencies, build outputs and model readiness are not verified."; return }
    $forward=@()
    if ($Action -eq 'build' -and $meta.framework -eq 'winui') {
        if (!$Feed) { Reject-Usage 'WinUI build requires --feed PATH' }
        $forward=@('-Feed',(Get-StarterPath $Feed))
    } elseif ($Feed) { Reject-Usage 'Only WinUI takes --feed' }
    if ($Action -eq 'run' -and $Smoke) { $forward=@('-Smoke') }
    & "$PSHOME/pwsh" -NoProfile -File "$folder/$Action.ps1" @forward
}
