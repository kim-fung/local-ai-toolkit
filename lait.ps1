#Requires -Version 7.0
# Parse literal tokens so abbreviated switches cannot grant permission.
$ErrorActionPreference='Stop'
$quickHelp=@'
./lait <command> [options]
Local AI Toolkit · ./local-ai-toolkit is the long form.
  models installed      Start here: preview a list of the models already on this PC
  models use --id ID    Steps for one of them; add --destination PATH to preview an app
  setup                 Checklists; try setup --goal demo
  menu                  Choose a guided preview interactively
  readiness --demo      Check bundled search source metadata
  demo                  Preview the synthetic search; --run-local runs it
  new search --framework dotnet    Preview a .NET starter
  new summarize         Preview a Foundry Local app: summaries, chat, documents
  agents list           Find the project skill route for your host
  models list           Show expected files, not installed models
  benchmark             Preview a synthetic comparison (-RunBenchmark to run)
  help --all            Show all commands, options and execution grants
  --version             Show the checkout version
Most commands show a preview first. Building an app or using --hardware can download files. See docs/cli.md.
'@
$usage=@'
./lait <command> [options]
Automation: pwsh -NoProfile -File ./lait.ps1 <command> [options]
Long form: ./local-ai-toolkit
For noninteractive use, supply -Goal with guide or recommend.
  help [--all] | --version                 (-RunLocal and --run-local are equivalent)
  setup [--goal demo|dotnet|electron|explorer [--json]]   instructions only
  readiness --demo [--json]                check bundled source metadata only
  menu | demo [--run-local] [--json]       guided previews or a synthetic offline search
  new [CAPABILITY]                         [--framework winui|dotnet|electron|foundry|server] [--destination PATH] [--apply]
  add CAPABILITY                           --project PATH [--framework NAME] [--apply] (separate sibling project)
  plan CAPABILITY                          --project PATH [--inspect-project]
  add CAPABILITY                           --project PATH --integrate [--undo] (--plan | --apply --expected-plan ID)
    Integrated: search, chat, summarize, knowledge, ocr, extraction,
                classification, caption, transcription, embeddings. Use --json on read-only plans.
                                           [--provider foundry] adds working summaries, chat and document answers (.NET)
  build                                    --project PATH [--feed PATH] [--apply]
  run                                      --project PATH [--run-local] [--smoke]
  validate                                 --project PATH
  devices [--inspect] | explain [--goal NAME] [--provider NAME]
  export                                   --destination NEW.json [--apply] (blank redacted report)
  agents list | agents check [--host-name NAME]
  agents install|update|rollback|uninstall --project PATH --host-name NAME [--skill ID] [--apply [--expected-plan ID]]
  agents verify                            --project PATH --host-name NAME [--skill ID] (managed files only)
  models search | models recommend         [--task NAME] [--memory 8GB] [--provider NAME] [--architecture x64] [--offline]
  models info                              --model ID
  providers                                [--task NAME] [--provider NAME]
  compare                                  --model ID --other ID
  guide                                    [-Goal existing|install|winui|search|vision|chat|performance|release]
  init                                     [-Goal NAME] [-Provider NAME] [-HostName HOST]
  analyze                                  --project PATH [--inspect-markers | --inspect-project] [--json]
  diagnose                                 [-Issue setup|assets|quality|speed|skill]
  models compatibility                     -Model vision|search|compact|Small|Medium|Hybrid -Goal vision|search|chat|knowledge
  recommend                                [-Goal chat|search|knowledge|vision|ocr|speech|onnx] [-Provider NAME]
  readiness                                [-Inspect] (inventory and temporary SDK compilation)
  qualify                                  -Target winui|ocr|cpu|gpu|npu|foundry (print test plan only)
  report                                   (instructions for a redacted summary)
  install | update | rollback | uninstall  -Project PATH -HostName HOST [-Skill ID] [-Apply [-ExpectedPlan ID]]
  doctor                                  -Project PATH -HostName HOST [-Skill ID]
  models list                              [--json] (pins, not installed files)
  models installed                         [--inspect] [--duplicates] [--directory PATH] [--show-paths] [--json] (read-only)
  models use                               --id ID [--directory PATH] [--json] (how to use an installed model in an app)
                                           --destination PATH [--apply] creates an app that uses it
  models status                            --directory ABSOLUTE_PATH [--json] (check all five pins)
  runtime list                             [--json] (catalog routes, not installed runtimes)
  models verify                            --model minilm|compact|mobilenetv2 --path FILE [--json]
  models verify vision|search|compact|all  -Directory PATH
  examples list
  examples run winui|explorer|assistant|studio|meeting  [--run-local] (open prebuilt WinUI 3 app)
  examples run vision|search               -Directory PATH [-RunLocal]
  examples run documents                   -Model Lexical|FP32|Compact [-RunLocal]
  examples run qwen                        -Model Small|Medium|Hybrid [-RunLocal]
  examples run knowledge                   [-Model Small|Medium|Hybrid] [-RunLocal] (default Medium)
  evaluate retrieval                       [-RunLocal]
  evaluate generation                      [-Model Small|Medium|Hybrid] [-RunLocal]
  evaluate summarize                       --project PATH --model ID [--other ID] [--cache DIR] [--hardware NAME] [--notes PATH] [--destination NEW.json] [--show-text] [--run-local]
  benchmark local                          -Directory PATH [-RunLocal]
  benchmark                               [-RunBenchmark]
  test                                    [--run-tests] (skips SDK execution and integration builds)
  package                                 -Destination NEW_PATH [-WritePackages]
HOST: OpenCode, Copilot, Claude or Codex. Default skill: local-ai-toolkit.
Project skills: VSCode and VisualStudio share Copilot's .github/skills/ destination.
Changes and execution default to preview. A Foundry Local build downloads packages, and --hardware can download GPU or NPU support.
Nothing downloads a model unless you ask an app you created to.
See docs/cli.md for prerequisites, grants and exit codes.
'@
function Reject-Usage([string]$Reason) {
    [Console]::Error.WriteLine("USAGE: $Reason. See ./lait help.")
    exit 2
}

function Invoke-OfflineDemo([string]$Command,[bool]$RunLocal,[bool]$Json) {
    # Only fixed messages cross the diagnostic boundary, never compiler output or local paths.
    $status='preview'
    $next='./lait demo --run-local'
    $detail='Dry run: ./lait demo --run-local exercises the C# search adapter with three synthetic notices. No model or network.'
    if ($Command -eq 'readiness' -or $RunLocal) {
        $status='source_unavailable'
        $next='./lait readiness --demo'
        $detail='Restore src/SearchAdapter/LocalSearch.cs from the same trusted revision in a local checkout without symbolic links or junctions, then retry.'
        try {
            $path=$PSScriptRoot
            foreach ($part in 'src','SearchAdapter','LocalSearch.cs') {
                $path=Join-Path $path $part
                $item=Get-Item -LiteralPath $path -Force
                if ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
                    $item.PSIsContainer -ne ($part -ne 'LocalSearch.cs')) { throw 'Invalid demo input' }
            }
            if (!$item.Length) { throw 'Empty demo input' }
            $status='source_present'
            $detail='Demo source present. No compilation or execution checked. Review ./lait demo before granting --run-local.'
            $next='./lait demo'
        } catch { # Keep the redacted source_unavailable result.
        }
    }
    if ($RunLocal -and $status -eq 'source_present') {
        $status='execution_failed'
        $detail='Check the trusted source and local compilation policy in a fresh PowerShell 7.4+ session. Do not bypass policy. See docs/cli.md.'
        $next='./lait readiness --demo'
        try {
            # A persistent shell can retain an earlier checkout's compiled type or
            # reject a restored source. Isolate compilation and both probes together.
            $reply=@(& "$PSHOME/pwsh" -NoProfile -NonInteractive -Command {
                param($Source)
                $ErrorActionPreference='Stop'
                try {
                    Add-Type -LiteralPath $Source -WarningAction SilentlyContinue
                    $rows=[string[]]@('The office closes at noon.','Charging is available in the garage.','The cafe is on level 2.')
                    $hit=[Lait.Integration.LocalSearch]::Find('garage charging',$rows)
                    $miss=[Lait.Integration.LocalSearch]::Find('swimming pool',$rows)
                    if ($hit -isnot [int] -or $hit -ne 1 -or $null -ne $miss) { exit 1 }
                    $rows[$hit]
                } catch { exit 1 }
            } -Args $path 2>&1)
            if ($LASTEXITCODE -ne 0 -or $reply.Count -ne 1 -or $reply[0] -cne 'Charging is available in the garage.') {
                throw 'Unexpected demo result'
            }
            $status='verified'
            $detail="garage charging: $($reply[0]) [notice 2]`nswimming pool: No matching notice.`nKeyword lookup only. No model, user files or network."
            $next='./lait new search --framework dotnet'
        } catch { # Never return exception text, even for malformed source.
        }
    }
    $failed=$status -in 'source_unavailable','execution_failed'
    if ($Json) {
        [ordered]@{schema='lait-demo-1';command=$Command;status=$status;verified=($status -eq 'verified');detail=$detail;next=$next} | ConvertTo-Json -Compress
    } elseif ($failed) {
        [Console]::Error.WriteLine("FAILED: $detail Next: $next")
    } else {
        $detail
        "Next: $next"
        if ($status -eq 'verified') { 'Existing app: ./lait plan search --project PATH (outside the toolkit).' }
    }
    if ($failed) { exit 1 }
    exit 0
}

function Test-LocalEntry($Entry) {
    # Reject recall-on-open and recall-on-data-access before querying link metadata.
    $blocked=[int][IO.FileAttributes]::ReparsePoint -bor [int][IO.FileAttributes]::Offline -bor 0x40000 -bor 0x400000
    return !([int]$Entry.Attributes -band $blocked) -and !$Entry.LinkType
}

function Get-PinStatus($Asset,[string]$Folder) {
    $file=[IO.Path]::Combine($Folder,$Asset.name)
    try {
        $entry=Get-Item -LiteralPath $file -Force -ErrorAction Stop
        if ($entry.PSIsContainer -or !(Test-LocalEntry $entry)) { return 'unsafe_path' }
        if ($entry.Length -ne $Asset.bytes) { return 'size_mismatch' }
        Assert-Asset $Asset $file | Out-Null
        return 'verified'
    } catch {
        if ($_.Exception.Message -like 'Wrong digest:*') { return 'digest_mismatch' }
        if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { return 'missing' }
        return 'unavailable'
    }
}

function Show-PackStatus([string]$Path,[bool]$Json) {
    $result=[ordered]@{schema='lait-status-1';command='models status';status='manifest_error';verified=$false;readiness='unknown';
        storageBytes=$null;verifiedBytes=0;files=@();packs=@();next='Restore the reviewed manifest and scripts together from a trusted checkout.'}
    $code=1
    try {
        . "$PSScriptRoot/examples/pretrained/assets.ps1"
        $items=@(Read-AssetPlan)
        $groups=[ordered]@{
            vision=@($items | Where-Object task -eq Vision)
            search=@($items | Where-Object task -eq Retrieval)
            compact=@($items | Where-Object { $_.task -eq 'Compact' -or $_.name -eq 'vocab.txt' })
        }
        $expected='mobilenetv2-12.onnx','synset.txt','minilm.onnx','minilm-avx2.onnx','vocab.txt'
        if ($items.Count -ne 5 -or @($expected | Where-Object { $_ -cnotin $items.name }).Count) { throw 'Invalid pins' }

        $result.status='unsafe_path'
        $result.next='Choose an existing absolute local folder below the drive root outside the checkout. Avoid aliases, links, network and cloud storage.'
        if (![IO.Path]::IsPathFullyQualified($Path) -or $Path -match '^[\\/]{2}|[\\/]\.\.?([\\/]|$)' -or
            ($IsWindows -and ($Path -notmatch '^[a-z]:[\\/]' -or $Path.Substring(2) -match '[:~*?]|[. ]([\\/]|$)|[\\/](con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³]) *(\.|[\\/]|$)'))) { throw 'Unsafe path' }
        $folder=Resolve-AssetRoot $Path
        if (![IO.Directory]::Exists($folder)) { throw 'Missing folder' }
        $result.status='incomplete'
        $result.next='Do not run affected packs. Check names and permissions, use fully local unlinked files and restore mismatches from approved pins in models list --json. Retry status.'
        $result.storageBytes=0L
        $result.files=@(foreach ($item in $items) {
            $state=Get-PinStatus $item $folder
            $result.storageBytes+=$item.bytes
            if ($state -eq 'verified') { $result.verifiedBytes+=$item.bytes }
            [ordered]@{name=$item.name;bytes=$item.bytes;status=$state;verified=($state -eq 'verified')}
        })
        $result.packs=@(foreach ($pack in $groups.Keys) {
            $names=@($groups[$pack].name)
            $gaps=@($result.files | Where-Object { $_.name -in $names -and !$_.verified } | ForEach-Object name)
            $requires='Windows x64, pinned .NET and cached runtime DLLs'
            if ($pack -eq 'compact') { $requires+=', AVX2 and shared vocab.txt from search' }
            [ordered]@{pack=$pack;files=$names;verified=(!$gaps.Count);gaps=$gaps;requires=$requires}
        })
        if ($result.verifiedBytes -eq $result.storageBytes) {
            $result.status='verified'; $result.verified=$true; $code=0
            $result.next='All pins match. Review terms and runner prerequisites before any separately approved run.'
        }
    } catch { # Never surface input paths or raw filesystem errors.
    }
    if ($Json) { $result | ConvertTo-Json -Depth 5 -Compress }
    else {
        foreach ($file in $result.files) { "$($file.name): $($file.status) | expected $($file.bytes) bytes" }
        foreach ($pack in $result.packs) {
            $state=if ($pack.verified) { 'verified' } else { 'check ' + ($pack.gaps -join ', ') }
            "$($pack.pack): $state | requires (not checked): $($pack.requires)"
        }
        if ($result.files.Count) { "Verified $($result.verifiedBytes) of $($result.storageBytes) unique bytes." }
        "$($result.status) | Runtime readiness unknown. $($result.next)"
    }
    exit $code
}

function Show-ModelAssets([string]$Command,[string]$Model,[string]$Path,[bool]$Json) {
    $pins=[ordered]@{minilm='minilm.onnx';compact='minilm-avx2.onnx';mobilenetv2='mobilenetv2-12.onnx'}
    $result=[ordered]@{schema='lait-models-1';command=$Command;status='manifest_error';verified=$false;readiness='unknown';next='Restore the reviewed manifest and scripts together from a trusted checkout.'}
    $code=1
    try {
        . "$PSScriptRoot/examples/pretrained/assets.ps1"
        $items=@(Read-AssetPlan)
        if ($Command -eq 'models list') {
            $result.assets=@(foreach ($item in $items) {
                $pack=if ($item.task -eq 'Retrieval') { 'search' } else { $item.task.ToLowerInvariant() }
                $id=foreach ($key in $pins.Keys) { if ($pins[$key] -ceq $item.name) { $key } }
                [ordered]@{model=$id;pack=$pack;name=$item.name;bytes=$item.bytes;sha256=$item.sha256}
            })
            $result.status='not_checked'
            $result.next='For one graph use models verify --model ID --path FILE. Compact also requires vocab.txt from search.'
            $code=0
        } elseif ($Model -cnotmatch '\A[a-zA-Z0-9]+\z' -or !$pins.Contains($Model)) {
            $result.status='unsupported_model'
            $result.next='Choose minilm, compact or mobilenetv2 from models list. Other IDs have no single-file check.'
            $code=2
        } else {
            $result.model=$Model.ToLowerInvariant()
            $asset=$items | Where-Object name -CEQ $pins[$Model]
            $result.status='unsafe_path'
            $result.next='Use an absolute path to a local file in a folder below the drive root, outside the checkout. Avoid links, aliases and network drives.'
            if (![IO.Path]::IsPathFullyQualified($Path) -or $Path -match '^[\\/]{2}|[\\/]\.\.?([\\/]|$)|[\\/]$' -or
                ($IsWindows -and ($Path -notmatch '^[a-z]:[\\/]' -or $Path.Substring(2) -match '[:~*?]|[. ]([\\/]|$)|[\\/](con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³]) *(\.|[\\/]|$)'))) { throw 'Unsafe path' }
            $parent=Resolve-AssetRoot ([IO.Path]::GetDirectoryName($Path))
            $file=[IO.Path]::Combine($parent,[IO.Path]::GetFileName($Path))
            $entry=Get-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
            if (!$entry) {
                $result.status='unavailable'
                $result.next='Check the file path and read permissions for your approved local copy.'
            } elseif (!$entry.PSIsContainer -and (Test-LocalEntry $entry)) {
                if ($entry.Length -ne $asset.bytes) {
                    $result.status='size_mismatch'
                    $result.next="Do not run this file. Expected $($asset.bytes) bytes. Compare the $($asset.name) pin in models list --json and restore the approved revision."
                } else {
                    $result.status='unavailable'
                    $result.next='Ensure the file is readable and stable, then retry.'
                    try {
                        Assert-Asset $asset $file
                        $result.status='verified'
                        $result.verified=$true
                        $result.next='Graph bytes match. Runtime and target compatibility are unchecked. Verify companion files and review terms before use.'
                        $code=0
                    } catch {
                        if ($_.Exception.Message -like 'Wrong digest:*') {
                            $result.status='digest_mismatch'
                            $result.next='Do not run this file. Restore the approved pinned revision and verify again.'
                        }
                    }
                }
            }
        }
    } catch { # Return only the fixed diagnostic for the current step.
    }
    if ($Json) { $result | ConvertTo-Json -Depth 4 -Compress }
    else {
        foreach ($row in $result.assets) {
            $terms=($items | Where-Object name -CEQ $row.name).terms
            $hint=if ($row.model) { " | --model $($row.model)" }
            "$($row.pack) | $($row.name) | $($row.bytes) bytes | SHA256 $($row.sha256) | $terms$hint"
        }
        "$($result.status) | Runtime readiness unknown. $($result.next)"
    }
    exit $code
}

function Show-SetupGoal([string]$Goal,[bool]$Json) {
    $prerequisites='Windows, PowerShell 7.4+, trusted local checkout root without links. '
    switch ($Goal) {
        'demo' {
            $prerequisites+='No separate SDK or model needed.'
            $steps=@(
                './lait readiness --demo'
                './lait demo'
                'Review src/SearchAdapter/LocalSearch.cs before approving in-memory compilation.'
                './lait demo --run-local'
            )
            $expected='garage charging: notice 2; swimming pool: No matching notice.'
            $recovery='Restore the trusted adapter and retry readiness. If compilation is blocked, use an approved session; do not bypass policy.'
        }
        { $_ -in 'dotnet','electron' } {
            if ($Goal -eq 'dotnet') {
                $prerequisites+='For build and smoke: .NET SDK 9 or later.'
                $expected='search: printing and PASS: synthetic provider replies.'
            } else {
                $prerequisites+='For build and smoke: Node 22+. No Electron executable or package install needed.'
                $expected='PASS: search example, chat, search, input checks and simulated adapter recovery (Node only).'
            }
            $create="./lait new search --framework $Goal --destination 'C:\work\Guide'"
            $steps=@(
                "Replace C:\work\Guide throughout with a new private path outside the checkout under an existing fixed local folder. Review templates/$Goal."
                $create
                "$create --apply"
                "./lait validate --project 'C:\work\Guide'"
                'Review generated files before build and smoke.'
                "./lait build --project 'C:\work\Guide' --apply"
                "./lait run --project 'C:\work\Guide' --run-local --smoke"
            )
            $recovery='Keep any edits and compare against a fresh destination if validation fails. Missing build tools? Stop after validation and try ./lait setup --goal demo.'
        }
        'explorer' {
            $prerequisites+='Writable fixed storage, Windows x64, x64 .NET 10 or 11 SDK, Windows SDK target 10.0.26100.0.'
            $steps=@(
                'Stage the eight original signed archives in examples/winui-local-ai/feed.csv directly in examples/winui-local-ai/.local/feed without overwriting. Preview them and their licenses with pwsh -NoProfile -File ./examples/winui-local-ai/get-feed.ps1, then add -Download, or request them from your package administrator.'
                'pwsh -NoProfile -File ./examples/winui-local-ai/check-feed.ps1 -Directory "$PWD/examples/winui-local-ai/.local/feed"'
                'Require 8/8 size and SHA-256 matches before building. The build separately checks signatures.'
                'pwsh -NoProfile -File ./examples/local-ai-explorer/build.ps1'
                './lait examples run explorer'
                './lait examples run explorer --run-local'
            )
            $expected='Launch confirms process creation only. Check that Explorer opens, then choose Home > Explore the log > Find keywords to locate the ferry time without a model.'
            $recovery='Check the fixed local feed path, request approved replacements and recheck. Never bypass pins or signatures. Without the feed try ./lait setup --goal demo.'
        }
        default { Reject-Usage 'Use setup --goal demo|dotnet|electron|explorer [--json]' }
    }
    $notice='Instructions only; nothing inspected or run. Review and approve each step separately. Stop on nonzero exit.'
    if ($Json) {
        [ordered]@{schema='lait-setup-1';command='setup';goal=$Goal;inspected=$false;readiness='unknown';notice=$notice;prerequisites=$prerequisites;steps=$steps;expected=$expected;recovery=$recovery} | ConvertTo-Json -Compress
        return
    }
    $notice
    "Prerequisites: $prerequisites"
    for ($n=0; $n -lt $steps.Count; $n++) { "$($n+1). $($steps[$n])" }
    "Expected: $expected"
    "Recovery: $recovery"
}

try {
    if ($args.Count -eq 1 -and $args[0] -in '--version','-Version') { 'lait 1.0.0-beta.6'; exit 0 }
    if ((!$args.Count -and ![Console]::IsInputRedirected -and ![Console]::IsOutputRedirected) -or ($args.Count -eq 1 -and $args[0] -eq 'menu')) {
        . "$PSScriptRoot/tools/guide-project.ps1"
        $explicitMenu=$args.Count -gt 0
        try { $selection=Read-FirstAction } catch {
            if ($explicitMenu) { Reject-Usage 'The menu needs interactive input' }
            $quickHelp; exit 0
        }
        if (!$selection) { exit 0 }
        $args=@($selection)
    }
    if ($args.Count -eq 2 -and $args[0] -eq 'help' -and $args[1] -eq '--all') { $usage; exit 0 }
    if ($args.Count -gt 1 -and $args[-1] -eq '--help' -and !($args[0..($args.Count-2)] -notmatch '^[a-z]+$')) { $usage; exit 0 }
    $words=@()
    $i=0
    while ($i -lt $args.Count -and $args[$i] -cmatch '\A[A-Za-z]+\z') {
        $words+=$args[$i++].ToLowerInvariant()
    }
    $command=$words -join ' '
    $aliases=@{
        'agents install'='install'; 'agents verify'='doctor'; 'agents update'='update'
        'agents rollback'='rollback'; 'agents uninstall'='uninstall'; 'explain'='recommend'
    }
    if ($aliases.ContainsKey($command)) { $command=$aliases[$command] }
    $capability=$null
    if ($words.Count -eq 2 -and $words[0] -in 'new','add','plan') {
        $capability=$words[1]
        $command=$words[0]
    }
    if (!$args.Count -or $command -eq 'help' -or ($args.Count -eq 1 -and $args[0] -in '--help','-h')) {
        if ($command -eq 'help' -and $i -ne $args.Count) { Reject-Usage 'Unexpected help option' }
        $quickHelp
        exit 0
    }
    $required=@()
    $optional=@()
    $flags=@()
    $grant=''
    $tasks=@{vision='Vision';search='Retrieval';compact='Compact';all='All'}
    switch ($command) {
        'new' { $optional='Framework','Destination'; $grant='Apply' }
        'add' { $required=@('Project'); $optional='Framework','ExpectedPlan','Provider'; $grant='Apply'; $flags='Plan','Integrate','Undo','Json' }
        'plan' { $required=@('Project'); $grant='InspectProject'; $flags=@('Json') }
        'build' { $required=@('Project'); $optional=@('Feed'); $grant='Apply' }
        'run' { $required=@('Project'); $grant='RunLocal'; $flags=@('Smoke') }
        'validate' { $required=@('Project') }
        'setup' { $optional=@('Goal'); $flags=@('Json') }
        'demo' { $grant='RunLocal'; $flags=@('Json') }
        'devices' { $grant='Inspect' }
        'export' { $required=@('Destination'); $grant='Apply' }
        'agents list' {}
        'agents check' { $optional=@('HostName') }
        { $_ -in 'models search','models recommend','providers' } {
            $optional='Task','Memory','Provider','Architecture'; $flags=@('Offline')
        }
        'models info' { $required=@('Model') }
        'compare' { $required='Model','Other' }
        { $_ -in 'install','doctor','update','rollback','uninstall' } {
            $required='Project','HostName'
            $optional=@('Skill')
            if ($_ -ne 'doctor') { $grant='Apply'; $optional+='ExpectedPlan' }
        }
        'models list' { $flags=@('Json') }
        'models installed' { $optional=@('Directory'); $grant='Inspect'; $flags='Duplicates','ShowPaths','Json' }
        'models use' { $required=@('Id'); $optional='Directory','Destination'; $grant='Apply'; $flags=@('Json') }
        'models status' { $required=@('Directory'); $flags=@('Json') }
        'runtime list' { $flags=@('Json') }
        'models verify' { $required='Model','Path'; $flags=@('Json') }
        'init' { $optional='Goal','Provider','HostName' }
        'analyze' { $required=@('Project'); $grant='InspectMarkers'; $flags='InspectProject','Json' }
        'diagnose' { $optional=@('Issue') }
        'models compatibility' { $required='Model','Goal' }
        'guide' { $optional=@('Goal') }
        'recommend' { $optional='Goal','Provider' }
        'readiness' { $grant='Inspect'; $flags='Demo','Json' }
        'qualify' { $required=@('Target') }
        'report' {}
        { $_ -in 'examples run knowledge','evaluate generation' } { $optional=@('Model'); $grant='RunLocal' }
        'evaluate retrieval' { $grant='RunLocal' }
        'evaluate summarize' { $required='Project','Model'; $optional='Other','Cache','Hardware','Notes','Destination'; $grant='RunLocal'; $flags=@('ShowText') }
        'examples list' {}
        { $_ -in 'examples run winui','examples run explorer','examples run assistant','examples run studio','examples run meeting' } { $grant='RunLocal' }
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
        if ($token -cmatch '\A-([A-Za-z]+)\z') { $key=$Matches[1] }
        elseif ($token -cmatch '\A--([A-Za-z]+(?:-[A-Za-z]+)*)\z') {
            $key=$Matches[1]
            $longNames=@{'run-local'='RunLocal';'host-name'='HostName';'inspect-markers'='InspectMarkers';'run-tests'='RunTests';'run-benchmark'='RunBenchmark';'write-packages'='WritePackages';'inspect-project'='InspectProject';'show-paths'='ShowPaths';'show-text'='ShowText';'expected-plan'='ExpectedPlan'}
            if ($longNames.ContainsKey($key)) { $key=$longNames[$key] }
            elseif ($key.Contains('-')) { Reject-Usage 'Unknown long option' }
        } else { Reject-Usage 'Expected a named option' }
        if ($options.ContainsKey($key)) { Reject-Usage "Duplicate -$key" }
        if ($key -eq $grant -or $key -in $flags) { $options[$key]=$true; continue }
        if ($key -notin ($required+$optional)) { Reject-Usage "Unsupported option -$key" }
        if ($i -ge $args.Count -or $args[$i] -match '\A\s*(?:-|\z)|[\r\n]') { Reject-Usage "Missing value for -$key" }
        $options[$key]=$args[$i++]
    }
    if ($command -eq 'doctor' -and !$options.Count) {
        Reject-Usage 'After skill installation, verify managed files with ./lait doctor --project PATH --host-name NAME. For environment checks preview ./lait readiness; for bundled source metadata use ./lait readiness --demo'
    }
    foreach ($key in $required) {
        if (!$options.ContainsKey($key)) { Reject-Usage "Required: -$key" }
    }

    # Scripts may throw, exit explicitly, or return normally without setting a status.
    $global:LASTEXITCODE=0
    if ($command -eq 'readiness' -and (($options.Json -and !$options.Demo) -or ($options.Demo -and $options.Inspect))) {
        Reject-Usage 'Use readiness --demo [--json] separately from --inspect'
    }
    if ($command -eq 'demo' -or $options.Demo) {
        Invoke-OfflineDemo $command ([bool]$options.RunLocal) ([bool]$options.Json)
    }
    if ($command -in 'models installed','models use') {
        if (($options.Duplicates -or $options.ShowPaths -or $options.Directory) -and $command -eq 'models installed' -and !$options.Inspect) { Reject-Usage 'Add --inspect to read model folders' }
        if ($options.Apply -and !$options.Destination) { Reject-Usage 'Use --apply with --destination' }
        $extra=@(foreach ($key in $options.Keys) { "-$key"; if ($options[$key] -isnot [bool]) { $options[$key] } })
        & "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$PSScriptRoot/tools/installed-models.ps1" -Action $words[-1] @extra
        exit $LASTEXITCODE
    }
    if ($command -eq 'models status') { Show-PackStatus $options.Directory ([bool]$options.Json) }
    if ($command -eq 'runtime list') {
        try { & "$PSScriptRoot/tools/catalog.ps1" -Action runtime @options }
        catch {
            $next='Restore the reviewed catalog and scripts together.'
            if ($options.Json) {
                [ordered]@{schema='lait-runtime-1';command='runtime list';status='catalog_error';readiness='unknown';routes=@();next=$next} | ConvertTo-Json -Compress
            } else { [Console]::Error.WriteLine($next) }
            exit 1
        }
        exit $LASTEXITCODE
    }
    if ($command -in 'models list','models verify') {
        Show-ModelAssets $command $options.Model $options.Path ([bool]$options.Json)
    }
    if ($command -eq 'setup' -and $options.Count) {
        if (!$options.Goal) { Reject-Usage 'Use setup --goal demo|dotnet|electron|explorer [--json]' }
        Show-SetupGoal $options.Goal.ToLowerInvariant() ([bool]$options.Json)
        exit 0
    }
    if ($options.Json) {
        if ($options.Apply -or ($command -eq 'add' -and !($options.Integrate -and $options.Plan))) { Reject-Usage 'JSON is for analysis and read-only plans' }
        $options.Remove('Json')
        $jsonOutput=$true
    } else { $jsonOutput=$false }
    if ($command -eq 'plan' -or ($command -eq 'analyze' -and $options.InspectProject) -or
        ($command -eq 'add' -and ($options.Integrate -or $options.Plan -or $options.Undo -or $options.ExpectedPlan))) {
        if ($options.InspectMarkers -or $options.Framework) { Reject-Usage 'Use a single inspection scope. Integration detects the framework.' }
        . "$PSScriptRoot/tools/starter.ps1"
        . "$PSScriptRoot/tools/inspect-project.ps1"
        . "$PSScriptRoot/tools/integration.ps1"
        $change=$null
        $lines=@(Invoke-Integration -Action $command -Capability $capability -Change ([ref]$change) @options)
        if ($jsonOutput) {
            [ordered]@{schema='lait-preview-1';command=$command;capability=$capability;inspected=[bool]($options.InspectProject -or $options.Integrate);planId=$change.planId;messages=$lines;change=$change} | ConvertTo-Json -Compress
        } else { $lines }
        exit 0
    }
    if ($options.Provider -and $command -eq 'add') { Reject-Usage 'Use --provider with --integrate' }
    if ($command -in 'new','add','build','run','validate','export') {
        . "$PSScriptRoot/tools/starter.ps1"
        Invoke-Starter -Action $command -Capability $capability @options
        exit $LASTEXITCODE
    }
    if ($command -in 'models search','models info','models recommend','compare','providers') {
        & "$PSScriptRoot/tools/catalog.ps1" -Action $words[-1] @options
        exit $LASTEXITCODE
    }
    if ($command -in 'agents list','agents check') {
        & "$PSScriptRoot/tools/agents.ps1" -Action $words[1] @options
        exit $LASTEXITCODE
    }
    if ($command -eq 'setup') {
        'Use PowerShell 7.4+ on Windows in this trusted checkout. Choose a local, private destination with an existing parent.'
        '1. ./lait readiness --demo checks source metadata only. If missing, restore the trusted checkout and retry.'
        '2. Preview ./lait demo. Only if approved: ./lait demo --run-local. Expect notice 2 and one no-match. No SDK or model needed.'
        '3. Preview ./lait new search --framework dotnet --destination C:\work\Guide outside the checkout. Review before --apply.'
        '4. After creation: ./lait validate --project C:\work\Guide. See docs/cli.md for prerequisites, smoke test and recovery.'
        'For project skills: ./lait agents list, then ./lait agents check --host-name VSCode (replace VSCode with your host).'
        'For WinUI preview ./lait new knowledge --framework winui.'
        'For exact steps: ./lait setup --goal demo|dotnet|electron|explorer [--json]'
        'No installation, device inspection or download performed.'
        exit 0
    }
    if ($command -eq 'devices') {
        if (!$options.Inspect) { 'Dry run: --inspect reads local Windows device hints. Inventory cannot prove placement.'; exit 0 }
        & "$PSScriptRoot/plugins/local-ai-toolkit/skills/local-ai-toolkit/scripts/inspect-windows.ps1" -Inspect
        exit $LASTEXITCODE
    }
    if ($command -in 'init','analyze','diagnose','models compatibility','qualify') {
        . "$PSScriptRoot/tools/guide-project.ps1"
        switch ($command) {
            'init' {
                . "$PSScriptRoot/tools/advise.ps1"
                Show-ProjectPlan @options
            }
            'analyze' {
                $lines=@(Show-ProjectMarkers @options)
                if ($jsonOutput) {
                    [ordered]@{schema='lait-preview-1';command='analyze';capability=$null;inspected=[bool]$options.InspectMarkers;planId=$null;messages=$lines} | ConvertTo-Json -Compress
                } else { $lines }
            }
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
            'readiness' {
                if (!$options.Inspect) { 'For the offline keyword demo only: ./lait readiness --demo [--json]. No inventory needed.' }
                Show-Readiness @options
            }
            'report' { Show-ReportInstructions }
        }
        exit $LASTEXITCODE
    }
    if ($command -eq 'guide') {
        $choices=[ordered]@{
            existing='Start with ./lait init -Goal ocr (replace ocr with your task). Preview ./lait analyze -Project <existing-project> for optional marker checks. Use ./lait diagnose if blocked.'
            install='Preview a managed copy: ./lait install -HostName OpenCode -Project <existing-project>. See docs/project-manager.md before -Apply.'
            winui='For a new Windows desktop app, start with examples/winui-local-ai/README.md. Keep inference behind a service, make cancellation explicit and retain a manual path. Preview the installed checks with ./lait qualify -Target winui. Existing WPF apps can keep their UI.'
            search='Preview ./lait new search --framework dotnet. For Electron instead: ./lait new search --framework electron. Try node examples/local-search/search.cjs guest solar panel without weights. For 120 notices: ./lait examples run documents -Model Compact. Review examples/document-search/README.md first.'
            vision='For image descriptions see examples/local-caption/README.md (synthetic images), examples/electron-image-service/README.md (simulated worker) or examples/windows-ai-operations/README.md (check device eligibility). For fixed labels only, review examples/pretrained/README.md and preview: ./lait examples run vision -Directory <verified-pack>.'
            chat='Read examples/cached-qwen/README.md. Preview ./lait examples run qwen -Model Medium for three fixed synthetic prompts. Requires exact cached files. No service or download.'
            performance='Use ./lait benchmark for a synthetic comparison. Preview a real encoder benchmark with ./lait benchmark local -Directory <verified-pack>. See examples/inference-bench/README.md.'
            release='Read docs/dependency-notices.md and docs/install.md. Preview ./lait package -Destination <new-directory>. Verify each archive with tools/verify-release.ps1 and an independently trusted digest.'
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
    if ($command -eq 'evaluate summarize') {
        if (!$options.RunLocal) {
            $source=if ($options.Notes) { "the notes in $($options.Notes)" } else { '20 tricky made-up notes. --notes takes your own folder of .txt files' }
            $text=if ($options.ShowText) { 'It also shows every note and summary' + $(if ($options.Destination) { ', and saves them in the report.' } else { '.' }) } else { 'It reports totals only. Add --show-text to read the notes and summaries.' }
            "Dry run: summarize $source. Uses each model once per note, then reports text checks, time and memory. $text No model downloads. With --hardware NAME, missing GPU or NPU support is downloaded. Add --run-local to run your built app."
            exit 0
        }
        . "$PSScriptRoot/tools/starter.ps1"
        $folder=Get-StarterPath $options.Project
        $arch=[Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
        $app="$folder/bin/Release/net10.0/win-$arch/Desk.exe"
        # Apps made before beta 6 use .NET 11.
        if (!(Test-Path -LiteralPath $app -PathType Leaf)) { $app="$folder/bin/Release/net11.0/win-$arch/Desk.exe" }
        # The Ollama and LM Studio app.
        if (!(Test-Path -LiteralPath $app -PathType Leaf)) { $app="$folder/bin/Desk.exe" }
        if (!(Test-Path -LiteralPath $app -PathType Leaf)) { throw 'Build the app first: ./lait build --project PATH --apply' }
        if ([IO.Path]::GetDirectoryName($app) -ceq [IO.Path]::GetFullPath("$folder/bin") -and ($options.Cache -or $options.Hardware)) { Reject-Usage '--cache and --hardware are for Foundry Local apps' }
        $params=@{App=$app;ShowText=[bool]$options.ShowText;Model=@($options.Model;$options.Other | Where-Object { $_ })}
        foreach ($pair in @('Cache','Cache'),@('Hardware','Hardware'),@('Notes','Notes'),@('Destination','Report')) { if ($options[$pair[0]]) { $params[$pair[1]]=$options[$pair[0]] } }
        & "$PSScriptRoot/examples/foundry-local-starter/summary-test/run.ps1" @params
        exit 0
    }
    if ($required -contains 'Project') {
        if ($options.ContainsKey('ExpectedPlan') -and (!$options.Apply -or $options.ExpectedPlan -cnotmatch '\A[A-F0-9]{64}\z')) {
            Reject-Usage 'Use --expected-plan with --apply and the exact 64-character Plan ID from the preview'
        }
        try { $route=& "$PSScriptRoot/tools/agents.ps1" -Action resolve -HostName $options.HostName }
        catch { Reject-Usage 'Unknown host. Choose a name from ./lait agents list' }
        if (!$route['Manager']) {
            Reject-Usage "Manual only: confirm the candidate path with ./lait agents check --host-name $($options.HostName). See docs/host-routes.md"
        }
        if ($options.HostName -ne $route.Manager) {
            "$($options.HostName) uses the shared $($route.Manager) destination $($route.Parent) and management history."
        }
        $options.HostName=$route.Manager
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
        '  Native workspaces: assistant (document library), studio (image review), meeting (transcripts)'
        '  Desktop: local-ai-explorer (./lait examples run explorer), winui-local-ai (./lait examples run winui), knowledge-explorer and receipt-review (WPF)'
        '  Terminal: private-notes, image-organizer, chat-console'
        '  Browser: examples/performance-dashboard/index.html'
        exit 0
    }
    $windowsApps=@{
        'examples run winui'=@('winui-local-ai','Desk','Office guide')
        'examples run explorer'=@('local-ai-explorer','Explorer','Local AI Explorer')
        'examples run assistant'=@('knowledge-assistant','Assistant','Knowledge assistant')
        'examples run studio'=@('image-studio','Studio','Image studio')
        'examples run meeting'=@('meeting-assistant','Meeting','Meeting notes')
    }
    if ($windowsApps.ContainsKey($command)) {
        $app,$binary,$title=$windowsApps[$command]
        if (!$options.RunLocal) {
            "Dry run: open the prebuilt WinUI 3 $title. Review examples/$app/README.md and build locally first. Add -RunLocal to launch. No installation or download."
            exit 0
        }
        if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
            'BLOCKED: the WinUI 3 example requires Windows x64.'
            exit 2
        }
        $folder=$PSScriptRoot
        $output=if ($binary -eq 'Explorer') {'app'} else {'net11.0-windows10.0.26100.0'}
        foreach ($part in 'examples',$app,'bin','Release',$output) {
            $folder=Join-Path $folder $part
            $item=Get-Item -LiteralPath $folder -Force -ErrorAction SilentlyContinue
            if (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                "BLOCKED: missing or linked WinUI build directory. See examples/$app/README.md."
                exit 2
            }
        }
        foreach ($name in "$binary.exe","$binary.dll",'Microsoft.ui.xaml.dll','Microsoft.UI.Xaml.Controls.dll') {
            $file=Get-Item -LiteralPath (Join-Path $folder $name) -Force -ErrorAction SilentlyContinue
            if (!$file -or $file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                "BLOCKED: incomplete WinUI build. See examples/$app/README.md."
                exit 2
            }
        }
        Start-Process -FilePath (Join-Path $folder "$binary.exe") -WorkingDirectory $folder
        "Started $title. Models are optional."
        exit 0
    }
    if ($words[0] -eq 'models' -or $options.Directory -or $options.Destination) {
        . "$PSScriptRoot/examples/pretrained/assets.ps1"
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
            $detail=if($qwen){'stage a verified copy of the selected local Qwen cache and generate three synthetic answers'}
            elseif($options.Model -eq 'Lexical'){'evaluate synthetic documents in a temporary store; no model files required'}
            else{'evaluate synthetic documents using the MiniLM pack staged under $env:TEMP/local-ai-toolkit/models'}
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
        $plan='run tools/test-all.ps1 -SkipExamples with temporary fixtures, SDK contract checks and packages; skips SDK execution, integration builds and Node/.NET examples'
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
            $path=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/lait-$([guid]::NewGuid()).json"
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
    $message=$_.Exception.Message
    if ($jsonOutput) {
        [ordered]@{schema='lait-preview-1';command=$command;capability=$capability;planId=$null;error=$message} | ConvertTo-Json -Compress
    } else { [Console]::Error.WriteLine("FAILED: $message") }
    exit 1
}
