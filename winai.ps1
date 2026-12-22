#Requires -Version 7.0
# Parse literal tokens so abbreviated switches cannot grant permission.
$ErrorActionPreference='Stop'
$usage=@'
./winai <command> [options]
Automation: pwsh -NoProfile -File ./winai.ps1 <command> [options]
For noninteractive use, supply -Goal with guide or recommend.
  help
  guide                                    [-Goal existing|install|winui|search|vision|chat|performance|release]
  init                                     [-Goal NAME] [-Provider NAME] [-HostName HOST]
  analyze                                  -Project PATH [-InspectMarkers]
  diagnose                                 [-Issue setup|assets|quality|speed|skill]
  models compatibility                     -Model vision|search|compact|Small|Medium|Hybrid -Goal vision|search|chat|knowledge
  recommend                                [-Goal chat|search|knowledge|vision|ocr|speech|onnx] [-Provider NAME]
  readiness                                [-Inspect] (inventory and temporary SDK compilation)
  qualify                                  -Target winui|ocr|cpu|gpu|npu|foundry (print test plan only)
  report                                   (instructions for a redacted summary)
  install | update | rollback | uninstall  -Project PATH -HostName HOST [-Skill ID] [-Apply]
  doctor                                  -Project PATH -HostName HOST [-Skill ID]
  models list
  models verify vision|search|compact|all  -Directory PATH
  examples list
  examples run winui                       [-RunLocal] (open prebuilt Office guide)
  examples run vision|search               -Directory PATH [-RunLocal]
  examples run documents                   -Model Lexical|FP32|Compact [-RunLocal]
  examples run qwen                        -Model Small|Medium|Hybrid [-RunLocal]
  examples run knowledge                   [-Model Small|Medium|Hybrid] [-RunLocal] (default Medium)
  evaluate retrieval                       [-RunLocal]
  evaluate generation                      [-Model Small|Medium|Hybrid] [-RunLocal]
  benchmark local                          -Directory PATH [-RunLocal]
  benchmark                               [-RunBenchmark]
  test                                    [-RunTests]
  package                                 -Destination NEW_PATH [-WritePackages]
HOST: OpenCode, Copilot, Claude or Codex. Default skill: windows-local-ai.
Changes and execution default to preview. Built-in fixtures only. No downloads or services.
See docs/cli.md for prerequisites, grants and exit codes.
'@
function Reject-Usage([string]$Reason) {
    [Console]::Error.WriteLine("USAGE: $Reason. See ./winai help.")
    exit 2
}

try {
    $words=@()
    $i=0
    while ($i -lt $args.Count -and $args[$i] -cmatch '\A[A-Za-z]+\z') {
        $words+=$args[$i++].ToLowerInvariant()
    }
    $command=$words -join ' '
    if (!$args.Count -or $command -eq 'help' -or ($args.Count -eq 1 -and $args[0] -in '--help','-h')) {
        if ($command -eq 'help' -and $i -ne $args.Count) { Reject-Usage 'Unexpected help option' }
        $usage
        exit 0
    }
    $required=@()
    $optional=@()
    $grant=''
    $tasks=@{vision='Vision';search='Retrieval';compact='Compact';all='All'}
    switch ($command) {
        { $_ -in 'install','doctor','update','rollback','uninstall' } {
            $required='Project','HostName'
            $optional=@('Skill')
            if ($_ -ne 'doctor') { $grant='Apply' }
        }
        'models list' {}
        'init' { $optional='Goal','Provider','HostName' }
        'analyze' { $required=@('Project'); $grant='InspectMarkers' }
        'diagnose' { $optional=@('Issue') }
        'models compatibility' { $required='Model','Goal' }
        'guide' { $optional=@('Goal') }
        'recommend' { $optional='Goal','Provider' }
        'readiness' { $grant='Inspect' }
        'qualify' { $required=@('Target') }
        'report' {}
        { $_ -in 'examples run knowledge','evaluate generation' } { $optional=@('Model'); $grant='RunLocal' }
        'evaluate retrieval' { $grant='RunLocal' }
        'examples list' {}
        'examples run winui' { $grant='RunLocal' }
        { $_ -in 'models verify vision','models verify search','models verify compact','models verify all' } {
            $required=@('Directory')
        }
        { $_ -in 'examples run vision','examples run search' } {
            $required=@('Directory')
            $grant='RunLocal'
        }
        { $_ -in 'examples run documents','examples run qwen' } {
            $required=@('Model')
            $grant='RunLocal'
        }
        'benchmark local' { $required=@('Directory'); $grant='RunLocal' }
        'benchmark' { $grant='RunBenchmark' }
        'test' { $grant='RunTests' }
        'package' { $required=@('Destination'); $grant='WritePackages' }
        default { Reject-Usage 'Unknown or incomplete command' }
    }
    $options=@{}
    while ($i -lt $args.Count) {
        $token=$args[$i++]
        if ($token -cnotmatch '\A-([A-Za-z]+)\z') { Reject-Usage 'Expected a named option' }
        $key=$Matches[1]
        if ($options.ContainsKey($key)) { Reject-Usage "Duplicate -$key" }
        if ($key -eq $grant) { $options[$key]=$true; continue }
        if ($key -notin ($required+$optional)) { Reject-Usage "Unsupported option -$key" }
        if ($i -ge $args.Count -or $args[$i] -match '\A\s*(?:-|\z)|[\r\n]') { Reject-Usage "Missing value for -$key" }
        $options[$key]=$args[$i++]
    }
    foreach ($key in $required) {
        if (!$options.ContainsKey($key)) { Reject-Usage "Required: -$key" }
    }

    # Scripts may throw, exit explicitly, or return normally without setting a status.
    $global:LASTEXITCODE=0
    if ($command -in 'init','analyze','diagnose','models compatibility','qualify') {
        . "$PSScriptRoot/tools/guide-project.ps1"
        switch ($command) {
            'init' {
                . "$PSScriptRoot/tools/advise.ps1"
                Show-ProjectPlan @options
            }
            'analyze' { Show-ProjectMarkers @options }
            'diagnose' { Show-DiagnosticPlan @options }
            'qualify' { Show-TargetPlan @options }
            'models compatibility' { Show-ModelFit @options }
        }
        exit 0
    }
    if ($command -in 'recommend','readiness','report') {
        . "$PSScriptRoot/tools/advise.ps1"
        switch ($command) {
            'recommend' { Show-Recommendation @options }
            'readiness' { Show-Readiness @options }
            'report' { Show-ReportInstructions }
        }
        exit $LASTEXITCODE
    }
    if ($command -eq 'guide') {
        $choices=[ordered]@{
            existing='Start with ./winai init -Goal ocr (replace ocr with your task). Preview ./winai analyze -Project <existing-project> for optional marker checks. Use ./winai diagnose if blocked.'
            install='Preview a managed copy: ./winai install -HostName OpenCode -Project <existing-project>. See docs/project-manager.md before -Apply.'
            winui='For a new Windows desktop app, start with examples/winui-local-ai/README.md. Keep inference behind a service, make cancellation explicit and retain a manual path. Preview the installed checks with ./winai qualify -Target winui. Existing WPF apps can keep their UI.'
            search='Try node examples/local-search/search.cjs guest solar panel without weights. For 120 notices: ./winai examples run documents -Model Compact. Review examples/document-search/README.md first.'
            vision='For image descriptions see examples/local-caption/README.md (synthetic images), examples/electron-image-service/README.md (simulated worker) or examples/windows-ai-operations/README.md (check device eligibility). For fixed labels only, review examples/pretrained/README.md and preview: ./winai examples run vision -Directory <verified-pack>.'
            chat='Read examples/cached-qwen/README.md. Preview ./winai examples run qwen -Model Medium for three fixed synthetic prompts. Requires exact cached files. No service or download.'
            performance='Use ./winai benchmark for a synthetic comparison. Preview a real encoder benchmark with ./winai benchmark local -Directory <verified-pack>. See examples/inference-bench/README.md.'
            release='Read docs/dependency-notices.md and docs/install.md. Preview ./winai package -Destination <new-directory>. Verify each archive with tools/verify-release.ps1 and an independently trusted digest.'
        }
        $goal=$options.Goal
        if (!$goal) {
            'Choose a goal: ' + ($choices.Keys -join ', ')
            try { $goal=Read-Host 'Goal (Enter to exit)' }
            catch { Reject-Usage 'Use guide -Goal <name> in noninteractive mode' }
            if (!$goal) {exit 0}
        }
        if (!$choices.Contains($goal)) { Reject-Usage 'Unknown goal' }
        $choices[$goal]
        exit 0
    }
    if ($required -contains 'Project') {
        if ($options.HostName -notin 'OpenCode','Copilot','Claude','Codex') { Reject-Usage 'Unknown host' }
        & "$PSScriptRoot/tools/manage-project.ps1" -Action $command @options
        exit $LASTEXITCODE
    }
    if ($command -eq 'examples list') {
        'vision: MobileNetV2 classification on generated images'
        'search: MiniLM retrieval on built-in text'
        'documents: retrieval evaluation on synthetic campus notices; fixed staged pack for FP32/Compact'
        'qwen: three fixed synthetic generations on an exact local Qwen cache revision'
        'knowledge: retrieve evidence and generate an answer locally (default Medium)'
        'Separate applications (see examples/README.md for prerequisites and commands):'
        '  Desktop: winui-local-ai (WinUI 3; preview with ./winai examples run winui), knowledge-explorer and receipt-review (WPF)'
        '  Terminal: private-notes, image-organizer, chat-console'
        '  Browser: examples/performance-dashboard/index.html'
        exit 0
    }
    if ($command -eq 'examples run winui') {
        if (!$options.RunLocal) {
            'Dry run: open the prebuilt WinUI 3 Office guide with synthetic notices. Review examples/winui-local-ai/README.md and build locally first. Add -RunLocal to launch. No installation or download.'
            exit 0
        }
        if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
            'BLOCKED: the WinUI 3 example requires Windows x64.'
            exit 2
        }
        $folder=$PSScriptRoot
        foreach ($part in 'examples','winui-local-ai','bin','Release','net11.0-windows10.0.26100.0') {
            $folder=Join-Path $folder $part
            $item=Get-Item -LiteralPath $folder -Force -ErrorAction SilentlyContinue
            if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                'BLOCKED: missing or linked WinUI build directory. See examples/winui-local-ai/README.md.'
                exit 2
            }
        }
        foreach ($name in 'Desk.exe','Desk.dll','Microsoft.ui.xaml.dll','Microsoft.UI.Xaml.Controls.dll') {
            $file=Get-Item -LiteralPath (Join-Path $folder $name) -Force -ErrorAction SilentlyContinue
            if (!$file -or $file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                'BLOCKED: incomplete WinUI build. See examples/winui-local-ai/README.md.'
                exit 2
            }
        }
        Start-Process -FilePath (Join-Path $folder 'Desk.exe') -WorkingDirectory $folder
        'Started Office guide. Choose Find notice for keyword search. MiniLM is optional.'
        exit 0
    }
    if ($words[0] -eq 'models' -or $options.Directory -or $options.Destination) {
        . "$PSScriptRoot/examples/pretrained/assets.ps1"
    }
    if ($command -eq 'models list') {
        foreach ($item in Read-AssetPlan) {
            $label=if ($item.task -eq 'Retrieval') { 'search' } else { $item.task.ToLowerInvariant() }
            "$label | $($item.name) | $($item.bytes) bytes | SHA256 $($item.sha256) | $($item.terms)"
        }
        'Compact also requires vocab.txt from search.'
        exit 0
    }
    if ($command -eq 'examples run knowledge') {
        $model=if ($options.Model) { $options.Model } else { 'Medium' }
        if ($model -notin 'Small','Medium','Hybrid') { Reject-Usage 'Unknown knowledge model' }
        if (!$options.RunLocal) {
            "Dry run: retrieve evidence and generate locally ($model). Add -RunLocal to run examples/knowledge/run.ps1."
            exit 0
        }
        & "$PSScriptRoot/examples/knowledge/run.ps1" -Model $model -RunLocal
        exit $LASTEXITCODE
    }
    if ($words[0] -eq 'evaluate') {
        $runner='examples/retrieval-quality/run.ps1'
        $params=@{}
        $description='Both MiniLM exports; inspect the qualification results even on exit 0.'
        if ($command -eq 'evaluate generation') {
            $runner='examples/generation-quality/run.ps1'
            $params.Model=if ($options.Model) { $options.Model } else { 'Medium' }
            if ($params.Model -notin 'Small','Medium','Hybrid') { Reject-Usage 'Unknown generation model' }
            $description="Eight note questions ($($params.Model)); exit 1 on quality failure."
        }
        if (!$options.RunLocal) {
            "Dry run: $command with $runner. $description Add -RunLocal to run locally."
            exit 0
        }
        & "$PSScriptRoot/$runner" @params -RunLocal
        exit $LASTEXITCODE
    }
    if ($options.Model) {
        $qwen=$command -eq 'examples run qwen'
        $allowed=if($qwen){'Small','Medium','Hybrid'}else{'Lexical','FP32','Compact'}
        if ($options.Model -notin $allowed) {Reject-Usage 'Unknown model for this example'}
        if (!$options.RunLocal) {
            $detail=if($qwen){'stage a verified copy of the selected local Qwen cache and generate three synthetic answers'}else{'evaluate synthetic documents in a temporary store; neural options use the staged MiniLM pack'}
            "Dry run: $detail ($($options.Model)). Add -RunLocal to permit compilation and execution."
            exit 0
        }
        if ($qwen) { & "$PSScriptRoot/examples/cached-qwen/run.ps1" -RunLocal -Model $options.Model -Mode Generate }
        else { & "$PSScriptRoot/examples/document-search/run.ps1" -RunLocal -Model $options.Model -Action Evaluate }
        exit $LASTEXITCODE
    }
    if ($command -eq 'benchmark local') {
        $directory=Resolve-AssetRoot $options.Directory
        if (!$options.RunLocal) {
            'Dry run: compare FP32 and Compact via eight fresh workers. Use -RunLocal to run verified cached models.'
            exit 0
        }
        & "$PSScriptRoot/examples/inference-bench/run.ps1" -Directory $directory -RunLocal
        exit $LASTEXITCODE
    }
    if ($options.Directory) {
        $directory=Resolve-AssetRoot $options.Directory
        $task=$tasks[$words[2]]
        $assets=@(Select-Assets $task)
        if ($words[0] -eq 'models') {
            foreach ($item in $assets) { Assert-Asset $item (Join-Path $directory $item.name) }
            "PASS: verified $($assets.Count) files for $task in $directory"
            exit 0
        }
        $plan="run $task locally with built-in fixtures and temporary compilation; requires $($assets.name -join ', ') in $directory"
    } elseif ($command -eq 'package') {
        $destination=Resolve-AssetRoot $options.Destination
        if (Test-Path -LiteralPath $destination) { throw 'Destination already exists' }
        $plan="build committed packages and checksums in $destination"
    } elseif ($command -eq 'test') {
        $plan='run tools/test-all.ps1 -SkipExamples with temporary fixtures and packages'
    } else {
        $plan='compare synthetic performance-lab samples using temporary JSON files'
    }
    if (!$options[$grant]) {
        "Dry run: $plan. Repeat with -$grant to proceed."
        exit 0
    }

    switch ($words[0]) {
        'examples' {
            & "$PSScriptRoot/examples/pretrained/run.ps1" -Task $task -Directory $directory -RunLocal
            exit $LASTEXITCODE
        }
        'benchmark' {
            $lab="$PSScriptRoot/examples/performance-lab"
            $path=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/wlai-$([guid]::NewGuid()).json"
            [IO.Directory]::CreateDirectory((Split-Path $path)) | Out-Null
            try {
                & "$lab/fixture.ps1" | ConvertTo-Json | Set-Content -LiteralPath $path
                & "$lab/compare.ps1" -Path $path
                exit $LASTEXITCODE
            } finally { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
        }
        'test' { & "$PSScriptRoot/tools/test-all.ps1" -SkipExamples }
        'package' { & "$PSScriptRoot/tools/package-all.ps1" -Destination $destination }
    }
    exit $LASTEXITCODE
} catch {
    [Console]::Error.WriteLine("FAILED: $($_.Exception.Message)")
    exit 1
}
