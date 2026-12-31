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
        if ($part -match '[. ]$|^(con|prn|aux|nul|com\d|lpt\d)(\.|$)|^\.(git|config|agents|opencode|claude|github|codex|local-ai-toolkit|.+-local-ai)$') { throw 'Protected or ambiguous path.' }
        $at=[IO.Path]::Combine($at,$part)
        $dir=[IO.DirectoryInfo]::new($at)
        if ($dir.LinkTarget -or ($dir.Exists -and ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint))) { throw 'Linked project path.' }
        if (!$dir.Exists -and !($AllowMissing -and $at -eq $path -and ![IO.File]::Exists($at))) { throw "Folder not found: $at. Create it first, or choose a new folder inside one that exists." }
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
    $plan.Add('LICENSE',"$repo/LICENSE")
    $plan.Add('NOTICE.md',"$repo/NOTICE.md")
    if ($Framework -ceq 'foundry') { $plan.Add('LocalFoundry.cs',"$repo/src/FoundryAdapter/LocalFoundry.cs") }
    if ($Framework -ceq 'server') { $plan.Add('LocalServer.cs',"$repo/src/LocalServer/LocalServer.cs") }
    if ($Framework -cin 'foundry','server') { $plan.Add('SummaryCheck.cs',"$repo/src/SummaryCheck/SummaryCheck.cs") }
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

# The marker and capability must be valid. Edits to the other files are normal and do not stop a build or run.
function Read-Starter([string]$Project) {
    $recovery='Keep the original. Generate the same starter in a new folder and compare before carrying changes over, or review and use the original local scripts.'
    $marker=Get-Item -Force -LiteralPath "$Project/lait-project.json" -ErrorAction SilentlyContinue
    if (!$marker -or $marker.PSIsContainer -or $marker.LinkType -or $marker.Length -gt 2048 -or ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Missing or invalid lait-project.json. $recovery" }
    $meta=Get-Content -Raw -LiteralPath $marker.FullName | ConvertFrom-Json
    if ($meta.format -isnot [string] -or $meta.format -cne 'lait-1' -or $meta.framework -isnot [string] -or $meta.capability -isnot [string] -or
        $meta.framework -cnotin $supported.Keys -or $meta.capability -cnotin $supported[$meta.framework]) { throw 'Unknown starter type.' }
    $file=Get-Item -Force -LiteralPath "$Project/capability.txt" -ErrorAction SilentlyContinue
    if (!$file -or $file.PSIsContainer -or $file.LinkType -or $file.Length -gt 1024 -or [IO.File]::ReadAllText($file.FullName).Trim() -cne $meta.capability) { throw "Changed capability. $recovery" }
    foreach ($name in 'build.ps1','run.ps1') {
        $file=Get-Item -Force -LiteralPath "$Project/$name" -ErrorAction SilentlyContinue
        if (!$file -or $file.PSIsContainer -or $file.LinkType) { throw "Missing or linked $name. $recovery" }
    }
    $meta
}

function Assert-Starter([string]$Project) {
    $recovery='You can keep edits: build and run still work. To compare with the original, create the same starter in a new folder.'
    $meta=Read-Starter $Project
    $plan=Get-StarterFiles $meta.framework
    $version=Get-StarterVersion
    $different=@()
    foreach ($name in $plan.Keys) {
        $path=Join-Path $Project $name
        if ($name.Contains('/')) { $null=Get-StarterPath (Split-Path $path) }
        if (!(Test-Path -LiteralPath $path)) { $different+="$name (missing)"; continue }
        $file=Get-Item -LiteralPath $path -Force
        if ($file.LinkType -or $file.PSIsContainer -or $file.Length -gt 1MB -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Invalid project input: $name" }
        # model.json is the user's choice of model.
        if ($name -in 'capability.txt','model.json') { continue }
        $hash=(Get-FileHash -LiteralPath $path).Hash
        if ($hash -cne (Get-FileHash -LiteralPath $plan[$name]).Hash) {
            $different+=$name
        }
    }
    if ($different.Count) { throw "Starter changed: $($different -join ', '). Possible edits or template drift since generation. $recovery" }
    if ($meta.generatorVersion -isnot [string] -or $meta.generatorVersion -cne $version) {
        throw "Missing or mismatched generatorVersion in lait-project.json (checkout $version). $recovery"
    }
    $meta
}

function Write-Starter([string]$Target, [string]$Framework, [string]$Capability, $Model) {
    $existing=[IO.Directory]::Exists($Target)
    if ($existing -and (Get-ChildItem -LiteralPath $Target -Force)) { throw 'Destination must be new or empty.' }
    $plan=Get-StarterFiles $Framework
    $stage=Join-Path (Split-Path $Target) ('.lait-stage-'+[guid]::NewGuid().ToString('N'))
    $moved=0
    $null=New-Item -ItemType Directory -Path $stage
    try {
        foreach ($name in $plan.Keys) {
            $out=Join-Path $stage $name
            [void][IO.Directory]::CreateDirectory((Split-Path $out))
            if ($name -eq 'capability.txt') { [IO.File]::WriteAllText($out,"$Capability`n") }
            elseif ($name -eq 'model.json' -and $Model) { [IO.File]::WriteAllText($out,($Model | ConvertTo-Json)+"`n") }
            else { [IO.File]::Copy($plan[$name],$out,$false) }
        }
        [ordered]@{format='lait-1';framework=$Framework;capability=$Capability;generatorVersion=Get-StarterVersion} | ConvertTo-Json | Set-Content -LiteralPath "$stage/lait-project.json" -Encoding utf8NoBOM
        $null=Assert-Starter $stage
        if (!$existing) { [IO.Directory]::Move($stage,$Target) }
        else {
            # Keep the existing empty directory and its ACLs. Never replace a collision.
            $null=Get-StarterPath $Target
            if (Get-ChildItem -LiteralPath $Target -Force) { throw 'Destination changed.' }
            # Publish the marker last. After a move, that file belongs to the user.
            foreach ($item in (Get-ChildItem -LiteralPath $stage -Force | Sort-Object { $_.Name -eq 'lait-project.json' })) {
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

function Get-StarterTarget([string]$Destination) {
    $target=Get-StarterPath $Destination -AllowMissing
    $repo=Split-Path $PSScriptRoot
    if ($target -eq $repo -or $target.StartsWith($repo+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) { throw 'Choose a destination outside this checkout.' }
    $target
}

function Invoke-Starter {
    param([string]$Action,[string]$Capability,[string]$Framework='winui',[string]$Destination,
          [string]$Project,[string]$Feed,[switch]$Apply,[switch]$RunLocal,[switch]$Smoke)
    $supported=@{winui=@('knowledge','search','chat','vision','ocr');dotnet=@('chat','vision','knowledge','search');electron=@('chat','search');foundry=@('summarize','chat','knowledge');server=@('summarize')}
    if ($Action -eq 'export') {
        if (!$Destination.EndsWith('.json',[StringComparison]::OrdinalIgnoreCase)) { Reject-Usage 'Choose a new .json file' }
        if (!$Apply) { 'Dry run: write a blank review report to a new JSON file with --apply. No logs or data collected.'; return }
        $file=Get-StarterPath $Destination -AllowMissing
        $text=[ordered]@{schema='lait-report-1';status='unverified';targetGroup='';operation='';runtime='';modelRevision='';observations=@();unresolved=@();fallback='';shareApproved=$false} | ConvertTo-Json
        $writer=[IO.File]::Open($file,'CreateNew','Write','None')
        try { $bytes=[Text.Encoding]::UTF8.GetBytes($text); $writer.Write($bytes,0,$bytes.Length) } finally { $writer.Dispose() }
        'Created a blank report. Record redacted aggregates only; review before sharing.'
        return
    }
    if ($Action -in 'new','add') {
        if (!$Capability) {
            if ($Apply -or $Action -eq 'add') { Reject-Usage 'Specify a capability before applying' }
            'Choose a starter: summarize, knowledge, search, chat, vision, ocr. Frameworks: winui, dotnet, electron, foundry, server (Ollama or LM Studio).'
            try { $Capability=Read-Host 'Capability (Enter to exit)' } catch { 'Use ./lait new knowledge --framework winui'; return }
            if (!$Capability) { return }
        }
        # Foundry Local is the default for summaries. The server starter is for Ollama and LM Studio.
        if ($Capability -eq 'summarize' -and !$PSBoundParameters.ContainsKey('Framework')) { $Framework='foundry' }
        $Capability=$Capability.ToLowerInvariant(); $Framework=$Framework.ToLowerInvariant()
        if ($Framework -notin $supported.Keys -or $Capability -notin $supported[$Framework]) { Reject-Usage 'Unsupported starter pairing. See docs/starters.md' }
        if ($Action -eq 'add') {
            # A nested C# starter can be picked up by the enclosing project's default build glob.
            if ($Project -match '(^|[\\/])\.{1,2}[\\/]*$') { Reject-Usage 'Name the existing project directory explicitly' }
            $Destination=$Project.TrimEnd('/','\')+"-lait-$Capability"
        }
        if (!$Destination) { $Destination=Join-Path (Split-Path (Split-Path $PSScriptRoot)) "Lait-$Capability" }
        if (!$Apply) { "Dry run: create $Framework $Capability source in $Destination. No existing files will be replaced. Review the template and repeat with --apply."; return }
        if ($Action -eq 'add') { $null=Get-StarterPath $Project }
        Write-Starter (Get-StarterTarget $Destination) $Framework $Capability
        return
    }
    if ($Action -eq 'build' -and !$Apply) { 'Dry run: build reviewed starter with --apply. WinUI requires --feed PATH. Foundry downloads about 270 MB of packages unless --feed has them.'; return }
    if ($Action -eq 'run' -and !$RunLocal) { 'Dry run: launch a trusted generated project with --run-local. Add --smoke for an automated check.'; return }
    $folder=Get-StarterPath $Project
    $meta=if ($Action -eq 'validate') { Assert-Starter $folder } else { Read-Starter $folder }
    if ($Action -eq 'validate') { "Matched $($meta.framework) $($meta.capability) starter inputs. Extra files, dependencies, build outputs and model readiness are not verified."; return }
    $forward=@()
    if ($Action -eq 'build' -and $meta.framework -eq 'winui' -and !$Feed) { Reject-Usage 'WinUI build requires --feed PATH' }
    if ($Feed) {
        if ($meta.framework -cnotin 'winui','foundry') { Reject-Usage 'Only WinUI and Foundry take --feed' }
        $forward=@('-Feed',(Get-StarterPath $Feed))
    }
    if ($Action -eq 'run' -and $Smoke) { $forward=@('-Smoke') }
    & "$PSHOME/pwsh" -NoProfile -File "$folder/$Action.ps1" @forward
}
