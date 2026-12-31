#Requires -Version 7.0
# Advisory routes only. Never pass project arguments on to a runner.
function Read-FirstAction {
    Write-Host @'
Local AI Toolkit
  1  Try search with sample notices
  2  Choose a coding agent
  3  Extend an existing app
  4  Preview a .NET search project
  5  Explore the desktop workbench
  6  Find a model
  7  Check my environment
  8  Troubleshoot a problem
  9  See the examples
  ?  All commands
Choices show guidance or previews. Press Enter to leave.
'@
    switch (Read-Host 'Choose 1–9 or ?') {
        '' { return }
        '1' { 'demo' }
        '2' { 'agents','list' }
        '3' { 'guide','--goal','existing' }
        '4' { 'new','search','--framework','dotnet' }
        '5' { 'examples','run','explorer' }
        '6' { 'models','search' }
        '7' { 'readiness' }
        '8' { 'diagnose' }
        '9' { 'examples','list' }
        '?' { 'help' }
        default { Reject-Usage 'Unknown menu choice' }
    }
}

function Show-TargetPlan([string]$Target) {
    $plans=@{
        winui=@('Launch the approved WinUI 3 build outside the checkout. Confirm process architecture, Windows App SDK delivery and package identity where required.',
                'Start a search, replace it, then close the window during startup. Reject late UI updates. Confirm all workers exit and manual operation survives missing assets.')
        ocr=@('Check package identity in the OCR worker and the exact installed language. Missing identity or language must preserve manual correction.',
              'Use the synthetic receipt. Compare every field and line break, including 19.98. Reject a flattened or incomplete replacement; retain the reviewed draft.')
        cpu=@('Lock the CPU reference build, graph, preprocessing, labels and fixtures. Separate startup from inference.',
              'Check known positives, negatives, malformed shapes and the exact output tolerance. Retain access to manual operation when the model is missing.')
        gpu=@('Match the CPU reference at production shapes. Record GPU adapter, driver, provider and observed partitions for the same request.',
              'Require separately authorized execution evidence. Report CPU partitions and transfers. Verify unavailable behavior with optional fallback disabled.')
        npu=@('Verify vendor, driver, provider, quantization, shapes and supported operators on the intended NPU.',
              'Require separately authorized execution evidence. For NPU-only policy, any CPU graph compute fails. Unknown partitions block the claim. Exercise the unavailable path.')
        foundry=@('Read docs/foundry-build.md before initializing any manager. Check isolation, telemetry, offline catalog and a verified disposable model copy.',
                  'Stop if outbound behavior or isolation is unknown. Direct GenAI output and DLL loading cannot establish manager activation.')
    }
    if (!$plans.ContainsKey($Target)) { Reject-Usage 'Unknown qualification target' }
    "UNVERIFIED: $Target test plan only. No inspection, installation, inference or tracing."
    'Obtain approval for each operation. Use a synthetic fixture and agree on quality, latency and fallback before measuring.'
    $plans[$Target]
    'Compare disconnected first launch, warm repeat and restart. Record attempted acquisition separately. Stop on unexpected transfer or silent fallback.'
    'Record build, target class, fixture, expected and observed outcome, budget, recovery and remaining gaps. Omit paths, IDs and raw content. See docs/target-qualification.md.'
}

function Show-ProjectPlan([string]$Goal,[string]$Provider,[string]$HostName) {
    if ($HostName -and $HostName -notin 'OpenCode','Copilot','Claude','Codex') { Reject-Usage 'Unknown host' }
    if ($Provider -and !$Goal) { Reject-Usage 'Specify -Goal with -Provider' }
    'Dry run: no project inspection, scaffolding or installation.'
    'Identify the existing feature boundary, offline requirements and manual fallback. Keep project data out of the first synthetic test.'
    if ($Goal) { Show-Recommendation -Goal $Goal -Provider $Provider }
    else { 'Choose a task with ./lait recommend or repeat init with -Goal (for example, -Goal ocr).' }
    'For a reviewed one-file edit, start with ./lait plan search --project PATH. Project inspection requires --inspect-project.'
    'Optional stack hints: preview ./lait analyze -Project <existing-project>.'
    if ($HostName) {
        "Optional skill: preview ./lait install -HostName $HostName -Project <existing-project>. For an existing managed copy use doctor instead of install."
    } else { 'Already have a project skill? Use doctor; otherwise see ./lait guide -Goal install.' }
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
    'Hints only. No contents read. Next: ./lait init -Goal <task>.'
}

function Show-DiagnosticPlan([string]$Issue='setup') {
    $checks=@{
        setup='Preview ./lait readiness. Separate missing SDK or runtime prerequisites from model failures. If blocked, keep the manual path.'
        assets='Compare ./lait models list with the intended pack. For staged files use models verify with the matching selection. Stop on a digest mismatch; never run an unverified replacement.'
        quality='For search, check that the right source comes back before you blame the model. For summaries, preview ./lait evaluate summarize --project PATH --model NAME --show-text and read every one. Exit 0 means it ran, not that the answers are right.'
        speed='Time a model on the same notes with ./lait evaluate summarize --project PATH --model NAME. The first run includes loading, so compare later runs too, and recheck quality before you switch.'
        skill='Use ./lait doctor -Project <existing-project> -HostName <host> for a managed copy. Check host and skill ID before considering update or rollback. A clean copy does not prove host discovery.'
    }
    if (!$checks.ContainsKey($Issue)) { Reject-Usage 'Unknown issue' }
    'Dry run: no checks performed. Choose -Issue setup, assets, quality, speed or skill.'
    $checks[$Issue]
    'Record unresolved checks as unknown with ./lait report.'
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
        "Unsupported pairing: $Model is for $role, not $Goal. See ./lait examples list."
        return
    }
    if ($Goal -eq 'knowledge') { 'Partial fit: knowledge needs both FP32 MiniLM and Qwen. See examples/knowledge/README.md for the fixed retrieval setup.' }
    if ($role -eq 'chat') {
        $example=if ($Goal -eq 'knowledge') { 'knowledge' } else { 'qwen' }
        "Generation: exact Qwen cache required. Preview ./lait examples run $example -Model $Model."
        return
    }
    . "$PSScriptRoot/../examples/pretrained/assets.ps1"
    $files=Select-Assets $tasks[$Model]
    "Required: $($files.name -join ', '). Check staged files with ./lait models verify $Model -Directory <verified-pack>."
    if ($Model -eq 'compact') { 'Requires AVX2. Compare it with the FP32 model using examples/pretrained/README.md.' }
    elseif ($Model -eq 'vision') { 'Fixed label classification only, not captioning or OCR.' }
    else { 'FP32 retrieval only. Compare with keyword search before integrating.' }
}
