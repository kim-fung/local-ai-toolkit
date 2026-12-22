#Requires -Version 7.0
# Advisory routes only. Never pass project arguments on to a runner.
function Show-ProjectPlan([string]$Goal,[string]$Provider,[string]$HostName) {
    if ($HostName -and $HostName -notin 'OpenCode','Copilot','Claude','Codex') { Reject-Usage 'Unknown host' }
    if ($Provider -and !$Goal) { Reject-Usage 'Specify -Goal with -Provider' }
    'Dry run: no project inspection, scaffolding or installation.'
    'Identify the existing feature boundary, offline requirements and manual fallback. Keep project data out of the first synthetic test.'
    if ($Goal) { Show-Recommendation -Goal $Goal -Provider $Provider }
    else { 'Choose a task with ./wlai.ps1 recommend or repeat init with -Goal (for example, -Goal ocr).' }
    'Optional stack hints: preview ./wlai.ps1 analyze -Project <existing-project>.'
    if ($HostName) {
        "Optional skill: preview ./wlai.ps1 install -HostName $HostName -Project <existing-project>. For an existing managed copy use doctor instead of install."
    } else { 'Already have a project skill? Use doctor; otherwise see ./wlai.ps1 guide -Goal install.' }
}

function Show-ProjectMarkers([string]$Project,[switch]$InspectMarkers) {
    $markers=[ordered]@{
        'global.json'='.NET SDK hint: confirm the target framework and architecture with the owner.'
        'Directory.Build.props'='MSBuild hint: confirm shared build settings before proposing dependencies.'
        'package.json'='JavaScript tooling hint: confirm the app host and isolate native work from the UI.'
        'pyproject.toml'='Python tooling hint: confirm the existing environment and packaging constraints.'
        'CMakeLists.txt'='CMake hint: confirm the native target and runtime deployment.'
    }
    if (!$InspectMarkers) {
        'Dry run: project not accessed. -InspectMarkers checks only root metadata for: ' + ($markers.Keys -join ', ')
        'Use only a trusted, stable local directory. No file contents, recursion or build scripts.'
        return
    }
    # Validate each ancestor before touching its children. Reject UNC, device,
    # drive-relative, stream, short-name and traversal syntax before any I/O.
    if ($IsWindows) {
        if ($Project -notmatch '^[A-Za-z]:[\\/]' -or $Project.Substring(2) -match '[:~]') { throw 'Expected absolute local project path' }
        $Project=$Project.Replace('/','\')
    } elseif ($Project -notmatch '^/[^/]' -or $Project.Contains('\')) { throw 'Expected absolute local project path' }
    $root=[IO.Path]::GetPathRoot($Project)
    $parts=$Project.Substring($root.Length).TrimEnd([IO.Path]::DirectorySeparatorChar).Split([IO.Path]::DirectorySeparatorChar)
    if (($parts -match '^$|[. ]$|[?*<>"|]|^(CON|PRN|AUX|NUL|COM\d|LPT\d)(\.|$)').Count) { throw 'Expected plain local project directory' }
    if ($IsWindows -and [IO.DriveInfo]::new($root).DriveType -ne 'Fixed') { throw 'Expected fixed local drive' }
    foreach ($part in $parts) {
        $root=[IO.Path]::Combine($root,$part)
        $dir=[IO.DirectoryInfo]::new($root)
        if (!$dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Missing or linked project directory' }
    }
    $found=$false
    foreach ($name in $markers.Keys) {
        $file=[IO.FileInfo]::new([IO.Path]::Combine($root,$name))
        if ($file.Attributes -eq -1) { continue }
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked project marker' }
        if ($file.Exists) { $found=$true; "${name}: $($markers[$name])" }
    }
    if (!$found) { 'No visible root markers. Ask the owner for the stack; do not infer absence.' }
    'Hints only. No contents read. Next: ./wlai.ps1 init -Goal <task>.'
}

function Show-DiagnosticPlan([string]$Issue='setup') {
    $checks=@{
        setup='Preview ./wlai.ps1 readiness. Separate missing SDK or runtime prerequisites from model failures. If blocked, keep the manual path.'
        assets='Compare ./wlai.ps1 models list with the intended pack. For staged files use models verify with the matching selection. Stop on a digest mismatch; never run an unverified replacement.'
        quality='Preview ./wlai.ps1 evaluate retrieval first. If sources are correct, preview ./wlai.ps1 evaluate generation. Check qualification separately from exit status; return sources alone on generation failure.'
        speed='Preview ./wlai.ps1 benchmark local -Directory <verified-pack>. Compare cold and warm latency separately and recheck quality before switching exports. The synthetic benchmark cannot establish device speed.'
        skill='Use ./wlai.ps1 doctor -Project <existing-project> -HostName <host> for a managed copy. Check host and skill ID before considering update or rollback. A clean copy does not prove host discovery.'
    }
    if (!$checks.ContainsKey($Issue)) { Reject-Usage 'Unknown issue' }
    'Dry run: no checks performed. Choose -Issue setup, assets, quality, speed or skill.'
    $checks[$Issue]
    'Record unresolved checks as unknown with ./wlai.ps1 report.'
}

function Show-ModelFit([string]$Model,[string]$Goal) {
    $roles=@{vision='vision'; search='search'; compact='search'; Small='chat'; Medium='chat'; Hybrid='chat'}
    if (!$roles.ContainsKey($Model) -or $Goal -notin 'vision','search','chat','knowledge') { Reject-Usage 'Unknown model or goal' }
    $role=$roles[$Model]
    'Dry run: example role only. Windows x64 and cached prerequisites required. Hardware, files, rights and quality NOT CHECKED.'
    if ($Goal -eq 'knowledge' -and $Model -eq 'compact') {
        'Unsupported pairing: knowledge pins FP32 MiniLM. Choose search for retrieval, not compact.'
        return
    }
    if ($role -ne $Goal -and !($Goal -eq 'knowledge' -and $role -ne 'vision')) {
        "Unsupported pairing: $Model is for $role, not $Goal. See ./wlai.ps1 examples list."
        return
    }
    if ($Goal -eq 'knowledge') { 'Partial fit: knowledge needs both FP32 MiniLM and Qwen. See examples/knowledge/README.md for the fixed retrieval setup.' }
    if ($role -eq 'chat') {
        $example=if ($Goal -eq 'knowledge') { 'knowledge' } else { 'qwen' }
        "Generation: exact Qwen cache required. Preview ./wlai.ps1 examples run $example -Model $Model."
        return
    }
    . "$PSScriptRoot/../examples/pretrained/assets.ps1"
    $files=Select-Assets $tasks[$Model]
    "Required: $($files.name -join ', '). Check staged files with ./wlai.ps1 models verify $Model -Directory <verified-pack>."
    if ($Model -eq 'compact') { 'Requires AVX2. Preview ./wlai.ps1 examples run documents -Model Compact with the documented staging path.' }
    elseif ($Model -eq 'vision') { 'Fixed label classification only, not captioning or OCR.' }
    else { 'FP32 retrieval only. Compare with keyword search before integrating.' }
}
