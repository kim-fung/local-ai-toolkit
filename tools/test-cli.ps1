#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot
$scratch=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/cli test $([guid]::NewGuid())"
$copy=Join-Path $scratch 'checkout'
$data=Join-Path $scratch 'fixtures'
$out=Join-Path $scratch 'packages'
$cli=Join-Path $repo 'lait.ps1'
$cases=0
function Check([int]$Status,[string]$Pattern,[string[]]$Tokens) {
    $lines=& pwsh -NoProfile -NonInteractive -File $cli @Tokens 2>&1
    if ($LASTEXITCODE -ne $Status -or ($lines -join "`n") -notmatch $Pattern) {
        throw "Unexpected status $LASTEXITCODE or output for [$Tokens]: $lines"
    }
    $script:cases++
}

function Check-Setup {
    $base='Windows, PowerShell 7.4+, trusted local checkout root without links. '
    $requirements=@{
        demo='No separate SDK or model needed.'
        dotnet='For build and smoke: .NET SDK 9 or later.'
        electron='For build and smoke: Node 22+. No Electron executable or package install needed.'
        explorer='Writable fixed storage, Windows x64, x64 .NET 10 or 11 SDK, Windows SDK target 10.0.26100.0.'
    }
    $starterChecks=@(
        "./lait validate --project 'C:\work\Guide'"
        "./lait build --project 'C:\work\Guide' --apply"
        "./lait run --project 'C:\work\Guide' --run-local --smoke"
    )
    $commands=@{
        demo=@('./lait readiness --demo','./lait demo','./lait demo --run-local')
        dotnet=@(
            "./lait new search --framework dotnet --destination 'C:\work\Guide'"
            "./lait new search --framework dotnet --destination 'C:\work\Guide' --apply"
        ) + $starterChecks
        electron=@(
            "./lait new search --framework electron --destination 'C:\work\Guide'"
            "./lait new search --framework electron --destination 'C:\work\Guide' --apply"
        ) + $starterChecks
        explorer=@(
            'pwsh -NoProfile -File ./examples/winui-local-ai/check-feed.ps1 -Directory "$PWD/examples/winui-local-ai/.local/feed"'
            'pwsh -NoProfile -File ./examples/local-ai-explorer/build.ps1'
            './lait examples run explorer'
            './lait examples run explorer --run-local'
        )
    }
    $results=@{demo='notice 2.*No matching notice';dotnet='synthetic provider replies';electron='Node only';explorer='ferry time'}
    foreach ($goal in $commands.Keys) {
        $text=& pwsh -NoProfile -NonInteractive -File $cli setup --goal $goal 2>&1
        if ($LASTEXITCODE) { throw "Setup failed: $goal" }
        $lines=@(& pwsh -NoProfile -NonInteractive -File $cli setup --json -Goal $goal.ToUpperInvariant() 2>&1)
        if ($LASTEXITCODE -or $lines.Count -ne 1) { throw "Expected one setup record: $goal" }
        $r=$lines[0] | ConvertFrom-Json
        if ($r.schema -cne 'lait-setup-1' -or $r.command -cne 'setup' -or $r.goal -cne $goal -or
            $r.inspected -isnot [bool] -or $r.inspected -or $r.readiness -cne 'unknown' -or
            $r.prerequisites -cne ($base+$requirements[$goal]) -or $r.expected -notmatch $results[$goal] -or !$r.recovery -or !$r.steps.Count -or
            $text[0] -cne $r.notice -or $text[1] -cne "Prerequisites: $($r.prerequisites)" -or
            $text[-2] -cne "Expected: $($r.expected)" -or $text[-1] -cne "Recovery: $($r.recovery)" -or
            $text.Count -ne $r.steps.Count+4) { throw "Invalid setup guidance: $goal" }
        if ($goal -eq 'explorer' -and ($r.steps[0] -notmatch 'eight original signed archives.*feed\.csv' -or
            $r.steps[2] -notmatch '8/8.*SHA-256.*signatures')) { throw 'Missing Explorer feed guidance' }
        # Exclude only the explanatory lines; unexpected commands must fail too.
        $actual=@($r.steps -cnotmatch '^(Review |Replace |Stage |Require )')
        if ($actual.Count -ne $commands[$goal].Count) { throw "Wrong setup command count: $goal" }
        for ($i=0; $i -lt $actual.Count; $i++) {
            if ($actual[$i] -cne $commands[$goal][$i]) { throw "Wrong $goal command at index ${i}: $($actual[$i])" }
        }
        for ($i=0; $i -lt $r.steps.Count; $i++) {
            if ($text[$i+2] -cne "$($i+1). $($r.steps[$i])") { throw "Setup step mismatch: $goal" }
        }
        $script:cases+=2
    }
    foreach ($bad in @(
        @('--json'), @('--goal'), @('--goal','--json'), @('--goal','other','--json'), @('--go','demo'),
        @('--goal','demo','-Goal','dotnet'), @('--goal','demo','--json','-Json'), @('--goal','demo','--inspect'),
        @('--goal','electron','--apply'), @('--goal','explorer','--run-local'), @('--goal','demo','--download')
    )) { Check 2 'USAGE:' (@('setup')+$bad) }
}

function Check-Model([int]$Code,[string]$Status,[string]$Id,[string]$File) {
    [string[]]$tokens=if ($Id) { 'verify','--model',$Id,'--path',$File } else { 'list' }
    $lines=@(& pwsh -NoProfile -NonInteractive -File $cli models @tokens --json 2>&1)
    if ($LASTEXITCODE -ne $Code -or $lines.Count -ne 1 -or $lines[0] -match 'cli test|privateSentinel|[\\/]|[a-z]:\\') {
        throw "Unexpected exit, extra output or private data for $Status"
    }
    $result=$lines[0] | ConvertFrom-Json
    if ($result.schema -cne 'lait-models-1' -or $result.status -cne $Status -or !$result.next -or
        $result.readiness -cne 'unknown' -or $result.verified -isnot [bool] -or $result.verified -ne ($Status -eq 'verified')) {
        throw "Unexpected model diagnostic for $Status"
    }
    if (($Status -eq 'size_mismatch' -and $result.next -notmatch 'Do not run.*models list --json') -or
        ($Status -eq 'verified' -and $result.next -notmatch 'Runtime and target compatibility are unchecked')) {
        throw "Missing model recovery boundary for $Status"
    }
    if (!$Id -and ($result.assets.Count -ne 5 -or ($result.assets | Where-Object model -eq minilm).bytes -ne 90405214 -or
        ($result.assets | Where-Object model -eq compact).bytes -ne 23046789 -or
        ($result.assets | Where-Object model -eq mobilenetv2).bytes -ne 13964571)) { throw 'Missing manifest pins' }
    $script:cases++
}

function Check-Status([string]$Folder,[string]$State,[long]$Bytes=0,[string]$Failed,[string]$Reason,[string]$GoodPacks) {
    $lines=@(& pwsh -NoProfile -NonInteractive -File $cli models status --directory $Folder --json 2>&1)
    if ($LASTEXITCODE -ne [int]($State -ne 'verified') -or $lines.Count -ne 1 -or $lines[0] -match 'cli test|privateSentinel|[\\/]') {
        throw "Status exit or redaction failure: $State"
    }
    $r=$lines[0] | ConvertFrom-Json
    if ($r.schema -cne 'lait-status-1' -or $r.status -cne $State -or $r.readiness -cne 'unknown' -or !$r.next -or
        $r.verified -isnot [bool] -or $r.verified -ne ($State -eq 'verified') -or $r.verifiedBytes -ne $Bytes) { throw "Bad status: $State" }
    if ($State -in 'unsafe_path','manifest_error') {
        if ($r.files.Count -or $r.packs.Count -or $null -ne $r.storageBytes) { throw 'Unexpected inspection' }
    } else {
        $compact=$r.packs | Where-Object pack -eq compact
        if ($r.files.Count -ne 5 -or $r.packs.Count -ne 3 -or $compact.requires -notmatch 'AVX2' -or 'vocab.txt' -notin $compact.files -or
            ($r.packs.pack -join ',') -cne 'vision,search,compact' -or (($r.packs | Where-Object verified).pack -join ',') -cne $GoodPacks) { throw 'Bad pack summary' }
        if ($Failed -eq '*') {
            if ($r.storageBytes -ne 127679757 -or ($r.files | Where-Object status -ne missing)) { throw 'Bad empty inventory' }
        } else {
            if ($r.storageBytes -ne 15) { throw 'Count shared vocabulary once' }
            foreach ($file in $r.files) {
                $expected=if ($file.name -eq $Failed) { $Reason } else { 'verified' }
                if ($file.status -cne $expected -or $file.verified -isnot [bool] -or $file.verified -ne ($expected -eq 'verified')) { throw "Bad file flag: $expected" }
            }
            foreach ($pack in $r.packs) {
                if ((!$pack.verified -and ($pack.gaps -join ',') -ne $Failed) -or ($pack.verified -and $pack.gaps.Count)) { throw 'Wrong recovery list' }
            }
        }
    }
    $script:cases++
}

function Check-Demo([int]$Code,[string]$Status,[string[]]$Tokens) {
    $lines=@(& pwsh -NoProfile -NonInteractive -File $cli @Tokens --json 2>&1)
    if ($LASTEXITCODE -ne $Code -or $lines.Count -ne 1 -or $lines[0] -match 'cli test|privateSentinel|fixture inventory|fixture SDK') {
        throw "Unexpected exit, extra output or private data for $Status"
    }
    $result=$lines[0] | ConvertFrom-Json
    if ($result.schema -cne 'lait-demo-1' -or $result.command -cne $Tokens[0] -or $result.status -cne $Status -or
        $result.verified -isnot [bool] -or $result.verified -ne ($Status -eq 'verified') -or !$result.detail -or !$result.next) {
        throw "Unexpected diagnostic for $Status"
    }
    if ($Status -eq 'verified' -and $result.next -cne './lait new search --framework dotnet') { throw 'Wrong demo follow-up' }
    $script:cases++
}

New-Item -ItemType Directory -Path $data | Out-Null
Push-Location -LiteralPath $scratch
try {
    Check 0 'Most commands show a preview first' @()
    Check 0 '(?s)PowerShell 7\.4\+ on Windows.*readiness --demo.*demo --run-local.*new search.*validate --project.*No installation' @('setup')
    Check 0 'Demo source present.*No compilation' @('readiness','--demo')
    Check 0 'Dry run:.*synthetic' @('demo')
    Check 0 '(?s)garage charging:.*notice 2.*swimming pool: No matching notice.*Next: \./lait new search --framework dotnet' @('demo','--run-local')
    Check 0 '"inspected":false' @('plan','chat','--project',$data,'--json')
    Check 0 '"schema":"lait-preview-1"' @('analyze','--project',$data,'--json')
    Check 1 '"planId":null,"error":"Choose one project' @('plan','chat','--project',$data,'--inspect-project','--json')
    Check 2 'USAGE' @('add','chat','--project',$data,'--apply','--json')
    Check 2 'USAGE' @('demo','--run')
    foreach ($choice in 1..9) {
        $preview=($choice | & pwsh -NoProfile -File $cli menu 2>&1) -join "`n"
        if ($LASTEXITCODE -or $preview -notmatch 'Choices show guidance' -or $preview -match 'FAILED:|USAGE:') { throw "Menu choice $choice failed" }
        $cases++
    }
    Check 0 '(?s)^\./lait .*RunBenchmark' @('help')
    Check 0 '(?s)models installed.*help --all.*Most commands show a preview first' @('--help')
    Check 0 '(?s)agents install.*agents verify.*RunBenchmark.*WritePackages' @('help','--all')
    Check 2 'USAGE:' @('help','--all','--apply')
    Check 2 'USAGE:' @('help','--al')
    if ($IsWindows) {
        Push-Location -LiteralPath $repo
        try {
            $message = ./lait guide -Goal existing
            if ($LASTEXITCODE -ne 0 -or $message -notmatch '\./lait init') { throw 'Short command failed' }
            $cases++
        } finally { Pop-Location }
    }
    Check 0 'minilm-avx2.onnx' @('models','list')
    Check 0 '^lait 1\.0\.0-beta\.6$' @('--version')
    Check 0 '(?s)not installed runtimes.*prior quality gate FAILED.*Windows ML' @('runtime','list')
    Check 0 '^\{"schema":"lait-runtime-1".*"readiness":"unknown"' @('runtime','list','--json')
    Check-Status $data incomplete 0 '*'
    Check-Status 'privateSentinel' unsafe_path
    Check-Status "$data/../fixtures" unsafe_path
    Check-Status '\\privateSentinel\share' unsafe_path
    Check-Status "$data/privateSentinel" unsafe_path
    Check-Model 0 not_checked
    Check-Model 2 unsupported_model privateSentinel "$data/privateSentinel"
    Check-Model 2 unsupported_model whisper-tiny-en "$data/privateSentinel"
    Check-Model 1 unavailable minilm "$data/privateSentinel"
    Check-Model 1 unsafe_path minilm $data
    Check-Model 1 unsafe_path minilm '\\privateSentinel\share\model.onnx'
    Check-Model 1 unsafe_path minilm 'privateSentinel.onnx'
    Check-Model 1 unsafe_path minilm "$data/../fixtures/privateSentinel"
    Check 0 'Memory budget: 8GB' @('models','recommend','--task','chat','--memory','8GB')
    Check 0 'minilm' @('models','recommend','--task','search','--memory','8GB','--offline')
    Check 0 'no project access' @('plan','search','--project',$data)
    Check 0 'Requested provider: Ollama' @('providers','--task','text','--provider','Ollama')
    Check 0 'minilm' @('models','info','--model','minilm')
    Check 0 'smollm2-135m' @('compare','--model','qwen2.5-0.5b','--other','smollm2-135m')
    Check 0 'Gemini' @('agents','list')
    Check 0 'Untested host' @('agents','check','--host-name','VisualStudio')
    Check 2 'managed files.*--project PATH --host-name NAME.*readiness.*readiness --demo' @('doctor')
    foreach ($name in 'Cursor','Windsurf','Gemini') {
        Check 2 "Manual only:.*agents check --host-name $name" @('agents','install','--project',$data,'--host-name',$name)
    }
    Check 0 'search: MiniLM' @('examples','list')
    Check 0 'No service' @('guide','-Goal','chat')
    Check 0 'without weights' @('guide','-Goal','search')
    Check 0 'winui-local-ai.*qualify -Target winui' @('guide','-Goal','winui')
    foreach ($target in 'winui','ocr','cpu','gpu','npu','foundry') {
        Check 0 "(?s)^UNVERIFIED: $target .*disconnected first launch.*target-qualification" @('qualify','-Target',$target)
    }
    Check 0 'CPU graph compute fails' @('qualify','-Target','npu')
    Check 2 'guide -Goal' @('guide')
    Check 0 'init -Goal ocr.*analyze.*diagnose' @('guide','-Goal','existing')
    Check 0 'Dry run: no project inspection' @('init')
    Check 0 '(?s)Start with LocalOCR.*Tesseract.*install -HostName Codex' @('init','-Goal','ocr','-Provider','LocalOCR','-HostName','Codex')
    Check 0 'project not accessed.*package.json' @('analyze','-Project',"$data/missing")
    Check 1 'Missing or linked' @('analyze','-Project',"$data/missing",'-InspectMarkers')
    Check 1 'absolute local' @('analyze','-Project','relative','-InspectMarkers')
    Check 0 'No visible root markers' @('analyze','-Project',$data,'-InspectMarkers')
    $sample=New-Item -ItemType Directory -Path "$scratch/sample app"
    [IO.File]::WriteAllText("$sample/package.json",'not JSON; private sentinel')
    $locked=[IO.File]::Open("$sample/package.json",'Open','ReadWrite','None')
    try {
        Check 0 '(?s)\A(?!.*private sentinel).*package.json: JavaScript.*No contents read' @('analyze','-Project',$sample.FullName,'-InspectMarkers')
    } finally { $locked.Dispose() }
    if ($IsWindows) {
        Check 1 'plain local' @('analyze','-Project',([IO.Path]::GetPathRoot($data)),'-InspectMarkers')
        $link=New-Item -ItemType Junction -Path "$scratch/alias" -Target $sample.FullName
        Check 1 'linked project' @('analyze','-Project',$link.FullName,'-InspectMarkers')
    }
    Check 0 'readiness' @('diagnose')
    Check 0 'models verify' @('diagnose','-Issue','assets')
    Check 0 'evaluate retrieval.*evaluate generation' @('diagnose','-Issue','quality')
    Check 0 'benchmark local' @('diagnose','-Issue','speed')
    Check 0 'doctor' @('diagnose','-Issue','skill')
    Check 0 'Fixed label' @('models','compatibility','-Model','vision','-Goal','vision')
    Check 0 '(?s)minilm-avx2.onnx, vocab.txt.*AVX2' @('models','compatibility','-Model','compact','-Goal','search')
    Check 0 'Unsupported pairing.*FP32' @('models','compatibility','-Model','compact','-Goal','knowledge')
    Check 0 'Partial fit' @('models','compatibility','-Model','search','-Goal','knowledge')
    Check 0 'knowledge -Model Medium' @('models','compatibility','-Model','Medium','-Goal','knowledge')
    Check 0 'Unsupported pairing' @('models','compatibility','-Model','Small','-Goal','vision')
    Check 0 'Dry run:.*-RunLocal' @('examples','run','qwen','-Model','Hybrid')
    Check 0 'Dry run:.*no model files required.*-RunLocal' @('examples','run','documents','-Model','Lexical')
    foreach ($export in 'FP32','Compact') {
        Check 0 'Dry run:.*\$env:TEMP/local-ai-toolkit/models.*-RunLocal' @('examples','run','documents','-Model',$export)
    }
    Check 0 'Dry run:.*-RunLocal' @('benchmark','local','-Directory',$data)
    Check 1 'Missing:' @('models','verify','vision','-Directory',$data)
    Check 0 'synthetic-only' @('benchmark','-RunBenchmark')
    if ($IsWindows) {
        Check 0 'Dry run:' @('install','-Project',$data,'-HostName','Codex')
        foreach ($name in 'VSCode','VisualStudio') {
            Check 0 '(?s)shared Copilot destination.*Dry run:.*\.github[\\/]skills[\\/]local-ai-toolkit' @('agents','install','--project',$data,'--host-name',$name)
        }
        Check 1 'not installed' @('doctor','-Project',$data,'-HostName','Codex')
    }
    if (Get-ChildItem -LiteralPath $data -Force) { throw 'Read-only commands wrote project files' }
    if ($IsWindows) {
        $managed=Join-Path $scratch 'editor project'
        New-Item -ItemType Directory -Path $managed | Out-Null
        $preview=& pwsh -NoProfile -NonInteractive -File $cli agents install --project $managed --host-name VSCode
        if ($LASTEXITCODE -or ($preview -join "`n") -cnotmatch '(?m)^Plan ID: ([A-F0-9]{64})$') { throw 'Missing editor plan' }
        $editorPlan=$Matches[1]
        Check 1 'Stale or incorrect plan' @('install','--project',$managed,'--host-name','Claude','--apply','--expected-plan',$editorPlan)
        if (Get-ChildItem -LiteralPath $managed -Force) { throw 'Stale plan wrote project files' }
        Check 0 'PASS: verified' @('agents','install','--project',$managed,'--host-name','VisualStudio','--apply','--expected-plan',$editorPlan)
        Check 0 'PASS: managed files' @('doctor','-Project',$managed,'-HostName','Copilot')
        Check 1 'Stale or incorrect plan' @('install','-Project',$managed,'-HostName','Copilot','-Apply','-ExpectedPlan',$editorPlan)
    }

    # Isolate every execution grant. Never recurse into test-all or load a runtime.
    $assets=Join-Path $copy 'examples/pretrained'
    New-Item -ItemType Directory -Path $assets,"$copy/tools" | Out-Null
    Copy-Item -LiteralPath $cli,"$repo/local-ai-toolkit.ps1" -Destination $copy
    $cli=Join-Path $copy 'lait.ps1'
    # No adapter, starter scripts, feed or Explorer in this fixture.
    Check-Setup
    Copy-Item -LiteralPath "$repo/tools/catalog.ps1","$repo/tools/agents.ps1" -Destination "$copy/tools"
    $fixtureCatalog=New-Item -ItemType Directory -Path "$copy/models/catalog"
    $row='{"id":"privateSentinel","route":"Local","task":"text","evidence":"documented-only"}'
    $catalogText='{"schemaVersion":1,"version":"1.0.0","reviewed":"2026-12-21","entries":['+$row+']}'
    foreach ($bad in @('{},','{"schemaVersion":1,"entries":[{"id":"privateSentinel"}]}',
        $catalogText.Replace('"route":"Local"','"route":" "'), $catalogText.Replace('"task":"text"','"task":null'),
        $catalogText.Replace('documented-only','tested'), $catalogText.Replace('2026-12-21','2026-02-30'),
        $catalogText.Replace($row,"$row,$row"))) {
        [IO.File]::WriteAllText("$fixtureCatalog/catalog.json",$bad)
        Check 1 '^\{"schema":"lait-runtime-1","command":"runtime list","status":"catalog_error","readiness":"unknown","routes":\[\],"next":"Restore the reviewed catalog and scripts together\."\}$' @('runtime','list','--json')
    }
    [IO.File]::WriteAllText("$fixtureCatalog/catalog.json",$catalogText)
    Check 0 '"route":"Local"' @('runtime','list','--json')
    Copy-Item -LiteralPath "$repo/tools/advise.ps1","$repo/tools/guide-project.ps1" -Destination "$copy/tools"
    $probe=New-Item -ItemType Directory -Path "$copy/plugins/local-ai-toolkit/skills/local-ai-toolkit/scripts"
    @'
[CmdletBinding()]param([switch]$Inspect)
if (!$Inspect) { throw 'Missing inventory grant' }
'fixture inventory'
'@ | Set-Content -LiteralPath "$probe/inspect-windows.ps1"
    @'
[CmdletBinding()]param([switch]$Inspect)
if (!$Inspect) { throw 'Missing SDK grant' }
'fixture SDK'
exit 2
'@ | Set-Content -LiteralPath "$copy/tools/test-windows-bindings.ps1"
    Check 0 'NOT CHECKED:.*-Inspect' @('readiness')
    Check 2 '(?s)fixture inventory.*fixture SDK' @('readiness','-Inspect')
    Check-Demo 0 preview @('demo')
    Check-Demo 1 source_unavailable @('readiness','--demo')
    Check-Demo 1 source_unavailable @('demo','--run-local')
    Check 1 '(?s)\A(?!.*cli test).*Restore src/SearchAdapter/LocalSearch.cs.*readiness --demo' @('demo','--run-local')
    if (Test-Path -LiteralPath "$copy/src") { throw 'Demo created missing inputs' }
    if ($IsWindows) {
        New-Item -ItemType Directory -Path "$scratch/linked/SearchAdapter" | Out-Null
        Copy-Item -LiteralPath "$repo/src/SearchAdapter/LocalSearch.cs" -Destination "$scratch/linked/SearchAdapter"
        New-Item -ItemType Junction -Path "$copy/src" -Target "$scratch/linked" | Out-Null
        try { Check-Demo 1 source_unavailable @('readiness','--demo') }
        finally { Remove-Item -LiteralPath "$copy/src" }
    }
    New-Item -ItemType Directory -Path "$copy/src/SearchAdapter" | Out-Null
    $source="$copy/src/SearchAdapter/LocalSearch.cs"
    [IO.File]::WriteAllText($source,'privateSentinel invalid source')
    $locked=[IO.File]::Open($source,'Open','ReadWrite','None')
    try { Check-Demo 0 source_present @('readiness','--demo') } finally { $locked.Dispose() }
    Check-Demo 1 execution_failed @('demo','--run-local')
    Check 1 '(?s)\A(?!.*(?:cli test|privateSentinel)).*Do not bypass policy' @('demo','--run-local')
    [IO.File]::WriteAllText($source,'namespace Lait.Integration { public static class LocalSearch { public static int Find(string q,string[] rows) => 1; } }')
    Check-Demo 1 execution_failed @('demo','--run-local')
    Copy-Item -LiteralPath "$repo/src/SearchAdapter/LocalSearch.cs" -Destination $source -Force
    Check-Demo 0 source_present @('readiness','-Demo')
    Check-Demo 0 verified @('demo','--run-local')
    # A second invocation in the same PowerShell session must check changed source.
    $reuse=@'
param($cli,$source)
$ErrorActionPreference='Stop'
$first=& $cli demo --run-local --json | ConvertFrom-Json
if ($LASTEXITCODE -or !$first.verified) { throw 'First session lookup failed' }
$original=[IO.File]::ReadAllBytes($source)
foreach ($changed in 'privateSentinel invalid source after load','public class UnrelatedDemoType {}') {
    try {
        [IO.File]::WriteAllText($source,$changed)
        $second=& $cli demo --run-local --json | ConvertFrom-Json
        if ($LASTEXITCODE -ne 1 -or $second.verified -or $second.status -cne 'execution_failed') { throw 'Stale assembly accepted' }
    } finally { [IO.File]::WriteAllBytes($source,$original) }
    $restored=& $cli demo --run-local --json | ConvertFrom-Json
    if ($LASTEXITCODE -or !$restored.verified) { throw 'Restored session lookup failed' }
}
'Changed source rejected'
'@
    [IO.File]::WriteAllText("$scratch/reuse.ps1",$reuse)
    $result=& pwsh -NoProfile -NonInteractive -File "$scratch/reuse.ps1" $cli $source 2>&1
    if ($LASTEXITCODE -or ($result -join '') -cne 'Changed source rejected') { throw 'Session reuse regression' }
    Copy-Item -LiteralPath "$repo/src/SearchAdapter/LocalSearch.cs" -Destination $source -Force
    $script:cases++
    Check 0 'Redacted report template' @('report')
    Check 0 'new search --framework dotnet.*new search --framework electron' @('guide','--goal','search')
    Check 0 'image descriptions.*electron-image-service.*fixed labels only' @('guide','-Goal','vision')
    Check 2 'recommend -Goal' @('recommend')
    Check 0 'Foundry Local.*llama.cpp' @('recommend','-Goal','chat')
    Check 0 'Windows ML.*ONNX Runtime' @('recommend','-Goal','search')
    Check 0 'Windows AI APIs.*Tesseract' @('recommend','-Goal','ocr')
    Check 0 '(?s)^Start with Ollama.*ask before switching.*Foundry Local' @('recommend','-Goal','chat','-Provider','Ollama')
    Check 0 'knowledge:.*Medium' @('examples','list')
    Check 0 'Dry run:.*WinUI 3.*-RunLocal' @('examples','run','winui')
    Check 2 'BLOCKED:.*WinUI' @('examples','run','winui','-RunLocal')
    Check 0 'Dry run:.*Local AI Explorer.*-RunLocal' @('examples','run','explorer')
    Check 2 'BLOCKED:.*WinUI' @('examples','run','explorer','--run-local')
    foreach ($app in 'assistant','studio','meeting') {
        Check 0 'Dry run:.*WinUI 3.*-RunLocal' @('examples','run',$app)
        Check 2 'BLOCKED:.*WinUI' @('examples','run',$app,'--run-local')
    }
    Check 0 '(?s)Separate applications.*knowledge-explorer.*receipt-review.*private-notes.*image-organizer.*chat-console.*performance-dashboard' @('examples','list')
    Check 0 'Dry run:.*Medium.*-RunLocal' @('examples','run','knowledge')
    Check 0 'Dry run:.*retrieval-quality/run.ps1.*-RunLocal' @('evaluate','retrieval')
    Check 0 'Dry run:.*20 tricky.*totals only.*--run-local' @('evaluate','summarize','--project','C:\none','--model','a:1')
    Check 0 'summarize the notes in C:\\mine\..*shows every note and summary, and saves' @('evaluate','summarize','--project','C:\none','--model','a:1','--notes','C:\mine','--show-text','--destination','C:\r.json')
    Check 2 'Required: -Model' @('evaluate','summarize','--project','C:\none')
    Check 0 'Dry run:.*generation-quality/run.ps1.*Medium.*-RunLocal' @('evaluate','generation')
    Copy-Item -LiteralPath "$repo/examples/pretrained/assets.ps1" -Destination $assets
    $items=Get-Content -LiteralPath "$repo/examples/pretrained/assets.json" -Raw | ConvertFrom-Json
    foreach ($item in $items) {
        $path=Join-Path $data $item.name
        [IO.File]::WriteAllText($path,'abc')
        $item.bytes=3
        $item.sha256=(Get-FileHash -LiteralPath $path).Hash
    }
    $items | ConvertTo-Json | Set-Content -LiteralPath "$assets/assets.json"
    @'
[CmdletBinding()]param($Task,$Directory,[switch]$RunLocal)
if (!$RunLocal -or !(Test-Path -LiteralPath $Directory)) {throw 'Bad runner arguments'}
"fixture $Task"
if ($Task -eq 'Retrieval') {exit 2}
exit 0
'@ | Set-Content -LiteralPath "$assets/run.ps1"
    @'
[CmdletBinding()]param($Action,$Project,$HostName,$Skill,[switch]$Apply)
"fixture $Action $HostName $Skill $Apply"
'@ | Set-Content -LiteralPath "$copy/tools/manage-project.ps1"
    '[CmdletBinding()]param([switch]$SkipExamples); "fixture skip=$SkipExamples"; exit 1' | Set-Content -LiteralPath "$copy/tools/test-all.ps1"
    '[CmdletBinding()]param($Destination); "fixture destination=$Destination"' | Set-Content -LiteralPath "$copy/tools/package-all.ps1"

    Check 0 'verified 5 files' @('models','verify','all','-Directory',$data)
    [IO.File]::WriteAllText("$data/privateSentinel.onnx",'ignored')
    Check-Status $data verified 15 -GoodPacks 'vision,search,compact'
    Check 0 '(?s)\A(?!.*(?:cli test|privateSentinel)).*compact: verified.*AVX2.*Verified 15 of 15.*Runtime readiness unknown' @('models','status','--directory',$data)
    Remove-Item -LiteralPath "$data/minilm-avx2.onnx"
    Check-Status $data incomplete 12 minilm-avx2.onnx missing 'vision,search'
    [IO.File]::WriteAllText("$data/minilm-avx2.onnx",'abc')
    [IO.File]::WriteAllText("$data/synset.txt",'short')
    Check-Status $data incomplete 12 synset.txt size_mismatch 'search,compact'
    [IO.File]::WriteAllText("$data/synset.txt",'abc')
    Check-Model 0 verified minilm "$data/minilm.onnx"
    Check-Model 0 verified mobilenetv2 "$data/mobilenetv2-12.onnx"
    Check-Model 0 verified compact "$data/minilm-avx2.onnx"
    $manifestPath=Join-Path $assets 'assets.json'
    $originalPlan=[IO.File]::ReadAllBytes($manifestPath)
    try {
        [IO.File]::WriteAllText($manifestPath,'privateSentinel broken manifest')
        Check-Model 1 manifest_error minilm "$data/minilm.onnx"
        Check-Status $data manifest_error
    } finally { [IO.File]::WriteAllBytes($manifestPath,$originalPlan) }
    if ($IsWindows) {
        $locked=[IO.File]::Open("$data/minilm.onnx",'Open','ReadWrite','None')
        try {
            Check-Model 1 unavailable minilm "$data/minilm.onnx"
            Check-Status $data incomplete 12 minilm.onnx unavailable 'vision,compact'
        } finally { $locked.Dispose() }
        $local=Get-Item -LiteralPath "$data/vocab.txt"
        $original=$local.Attributes
        try {
            $local.Attributes=[IO.FileAttributes]::Offline
            Check-Status $data incomplete 12 vocab.txt unsafe_path vision
        } finally { $local.Attributes=$original }
        $offline=New-Item -ItemType Directory -Path "$scratch/offline-parent"
        $child=New-Item -ItemType Directory -Path "$offline/data"
        $savedAttributes=$offline.Attributes
        try {
            $offline.Attributes=$savedAttributes -bor [IO.FileAttributes]::Offline
            Check-Status $child.FullName unsafe_path
            Check-Model 1 unsafe_path minilm "$child/minilm.onnx"
        } finally { $offline.Attributes=$savedAttributes }
        Check-Model 0 verified minilm "$data/minilm.onnx"
    }
    $private=Join-Path $scratch 'privateSentinel.onnx'
    [IO.File]::WriteAllText($private,'bad')
    Check-Model 1 digest_mismatch minilm $private
    [IO.File]::WriteAllText($private,'short')
    Check-Model 1 size_mismatch mobilenetv2 $private
    Remove-Item -LiteralPath $private
    New-Item -ItemType HardLink -Path $private -Target "$data/minilm.onnx" | Out-Null
    Check-Model 1 unsafe_path minilm $private
    Check-Status $data incomplete 12 minilm.onnx unsafe_path 'vision,compact'
    Remove-Item -LiteralPath $private
    $linkType=if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
    New-Item -ItemType $linkType -Path $private -Target $data | Out-Null
    Check-Model 1 unsafe_path minilm "$private/minilm.onnx"
    Check-Status $private unsafe_path
    Remove-Item -LiteralPath $private
    [IO.File]::WriteAllText("$data/vocab.txt",'bad')
    Check-Status $data incomplete 12 vocab.txt digest_mismatch vision
    Check 1 'Wrong digest' @('models','verify','compact','-Directory',$data)
    Check 0 'verified 2 files' @('models','verify','vision','-Directory',$data)
    foreach ($name in 'vision','search') {
        Check 0 'Dry run:.*-RunLocal' @('examples','run',$name,'-Directory',$data)
    }
    Check 0 'fixture Vision' @('examples','run','vision','-Directory',$data,'-RunLocal')
    Check 2 'fixture Retrieval' @('examples','run','search','-RunLocal','-Directory',$data)
    foreach ($example in 'cached-qwen','document-search','inference-bench') {
        $stub=New-Item -ItemType Directory -Path "$copy/examples/$example"
        @'
[CmdletBinding()]param([string]$Model,[string]$Action,[string]$Mode,[string]$Directory,[switch]$RunLocal)
if (!$RunLocal) { throw 'Missing explicit grant' }
if ($Directory) {
    if (!(Test-Path -LiteralPath $Directory)) {throw 'Missing fixture path'}
    'fixture benchmark local'
    exit 2
}
"fixture $Model $Action$Mode"
if ($Model -eq 'Small') {exit 1}
exit 0
'@ | Set-Content -LiteralPath "$stub/run.ps1"
    }
    Check 0 'fixture Medium Generate' @('examples','run','qwen','-Model','Medium','-RunLocal')
    Check 1 'fixture Small Generate' @('examples','run','qwen','-Model','Small','-RunLocal')
    Check 0 'fixture Compact Evaluate' @('examples','run','documents','-Model','Compact','-RunLocal')
    Check 2 'fixture benchmark local' @('benchmark','local','-Directory',$data,'-RunLocal')
    New-Item -ItemType Directory -Path "$copy/examples/knowledge","$copy/examples/retrieval-quality" | Out-Null
    '[CmdletBinding()]param($Model,[switch]$RunLocal); "knowledge $Model $RunLocal"; exit 1' | Set-Content -LiteralPath "$copy/examples/knowledge/run.ps1"
    '[CmdletBinding()]param([switch]$RunLocal); "retrieval $RunLocal"; exit 2' | Set-Content -LiteralPath "$copy/examples/retrieval-quality/run.ps1"
    New-Item -ItemType Directory -Path "$copy/examples/generation-quality" | Out-Null
    '[CmdletBinding()]param($Model,[switch]$RunLocal); "generation $Model $RunLocal"; exit 1' | Set-Content -LiteralPath "$copy/examples/generation-quality/run.ps1"
    Check 1 'knowledge Medium True' @('examples','run','knowledge','-RunLocal')
    Check 1 'knowledge Hybrid True' @('examples','run','knowledge','-Model','Hybrid','-RunLocal')
    Check 2 'retrieval True' @('evaluate','retrieval','-RunLocal')
    Check 1 'generation Medium True' @('evaluate','generation','-RunLocal')
    Check 1 'generation Hybrid True' @('evaluate','generation','-Model','Hybrid','-RunLocal')
    foreach ($name in 'install','update','uninstall','rollback') {
        Check 0 "fixture $name Claude sample True" @($name,'-Project',$data,'-HostName','Claude','-Skill','sample','-Apply')
    }
    Check 0 'fixture install Claude sample True' @('agents','install','--project',$data,'--host-name','Claude','--skill','sample','--apply')
    Check 0 'fixture doctor Claude sample False' @('agents','verify','--project',$data,'--host-name','Claude','--skill','sample')
    foreach ($action in 'update','rollback','uninstall') {
        Check 0 "fixture $action Copilot sample False" @('agents',$action,'--project',$data,'--host-name','vscode','--skill','sample')
        Check 0 "fixture $action Copilot sample True" @('agents',$action,'--project',$data,'--host-name','VisualStudio','--skill','sample','--apply')
    }
    Check 0 'fixture doctor Copilot sample False' @('agents','verify','--project',$data,'--host-name','VisualStudio','--skill','sample')
    Check 0 'fixture install Copilot sample False' @('install','-Project',$data,'-HostName','VSCode','-Skill','sample')
    Check 0 'Dry run:.*SDK contract checks.*skips SDK execution, integration builds.*-RunTests' @('test')
    Check 1 'fixture skip=True' @('test','--run-tests')
    Check 0 'Dry run:.*-RunBenchmark' @('benchmark')
    Check 0 'Dry run:.*-WritePackages' @('package','-Destination',$out)
    if (Test-Path -LiteralPath $out) { throw 'Package preview created output' }
    Check 0 ([regex]::Escape("fixture destination=$out")) @('package','-Destination',$out,'-WritePackages')
    Check 1 'already exists' @('package','-Destination',$data,'-WritePackages')

    foreach ($bad in @(
        @('examples','run','winui','-Run'), @('examples','run','winui','-Model','Medium'), @('examples','run','winui','-Directory',$data),
        @('qualify'), @('qualify','-Target','other'), @('qualify','-Target','winui','-Inspect'), @('qualify','-Target','gpu','-RunLocal'),
        @('init','-Apply'), @('init','-Provider','LocalOCR'), @('init','-HostName','other'),
        @('analyze','-InspectMarkers'), @('analyze','-Project',$data,'-Inspect'),
        @('analyze','-Project',$data,'-InspectMarkers','-inspectmarkers'),
        @('diagnose','-Issue','other'), @('diagnose','-Inspect'),
        @('models','compatibility','-Model','./file','-Goal','chat'),
        @('models','compatibility','-Model','Small','-Goal','chat','-RunLocal'),
        @('readiness','-Ins'), @('readiness','-Inspect','-inspect'), @('report','-Inspect'),
        @('readiness','--json'), @('readiness','--inspect','--json'), @('readiness','--demo','--inspect'),
        @('readiness','--demo','--run-local'), @('readiness','--demo','-Demo'), @('readiness','--demo','--project',$data),
        @('demo','--json','-Json'), @('demo','--json','--apply'), @('demo','--json','--inspect'),
        @('recommend','-Goal','chat','-Inspect'), @('recommend','-Goal','other'),
        @('recommend','-Goal','chat','-Provider','./tool.ps1'), @('evaluate','generation','-Run'),
        @('evaluate','generation','-Model','Other'), @('evaluate','retrieval','-Model','Medium'),
        @('evaluate','retrieval','-Inspect'), @('examples','run','knowledge','-Model','FP32','-RunLocal'),
        @('guide','-Apply'), @('guide','-Goal','other'), @('examples','run','qwen','-Model','FP32','-RunLocal'),
        @('examples','run','qwen','-RunLocal'), @('examples','run','documents','-Model','Small'),
        @('benchmark','local','-Directory',$data,'-RunBenchmark'), @('examples','run','qwen','-Model','Small','-Run'),
        @('help','-Apply'), @('test','-RunLocal'), @('install','-Apply'),
        @('install','-Project','-Apply','-HostName','Codex'),
        @('doctor','-Project',$data,'-HostName','Codex','-Apply'),
        @('agents','verify','--project',$data,'--host-name','VSCode','--apply'),
        @('agents','verify','--project',$data,'--host-name','VSCode','--expected-plan',('A'*64)),
        @('agents','update','--project',$data,'--host-name','VSCode','--expected-plan',('A'*64)),
        @('rollback','-Project',$data,'-HostName','Claude','-Apply','-ExpectedPlan','bad'),
        @('uninstall','-Project',$data,'-HostName','Claude','-Apply','--expected-plan',('A'*64),'-ExpectedPlan',('A'*64)),
        @('agents','update','--project',$data,'--host-name','VSCode','--app'),
        @('agents','rollback','--project',$data,'--host-name','VSCode','-HostName','Claude'),
        @('agents','uninstall','--host-name','VisualStudio','--apply'),
        @('agents','uninstall','--project',$data,'--host-name','VS*','--apply'),
        @('agents','uninstall','--project',$data,'--host-name','Gemini','--apply'),
        @('install','-Project',$data,'-HostName','Codex','-App'),
        @('models','verify','search','-Directory',$data,'-Download'),
        @('models','status'), @('models','status','--directory',$data,'--run-local'),
        @('models','status','--directory',$data,'--download'), @('models','status','--directory',$data,'-Directory',$data),
        @('models','status','--path',$data), @('models','status','--directory',$data,'--inspect'),
        @('runtime','list','--inspect'), @('runtime','list','--run-local'), @('runtime','list','--json','-Json'),
        @('runtime','list','--directory',$data), @('runtime','list','--provider','Ollama'), @('runtime','install'),
        @('models','verify','--model','minilm'),
        @('models','verify','--model','minilm','--path',$data,'--run-local'),
        @('models','verify','--model','minilm','--path',$data,'--download'),
        @('models','verify','--model','minilm','--path',$data,'-Path',$data),
        @('models','list','-Directory',$data), @('examples','run','compact','-RunLocal'),
        @('examples','run','vision','-Directory',$data,'-RunLocal','-ImageFile','input.ppm'),
        @('examples','run','search','-Directory',$data,'-RunLocal','-Ask'),
        @('benchmark','-RunBenchmark','-runbenchmark'), @('package','-Destination',$out,'-Apply')
    )) { Check 2 'USAGE:' $bad }
    foreach ($name in 'lait','local-ai-toolkit') {
        $cli=Join-Path $copy "$name.ps1"
        Check 0 '^lait 1\.0\.0-beta\.6$' @('--version')
        Check 0 '^\./lait ' @('help')
        Check 0 '"schema":"lait-setup-1"' @('setup','--goal','demo','--json')
        Check 2 'USAGE:' @('demo','--run')
        Check 2 'USAGE:' @('install','-Project',$data,'-HostName','Codex','-App')
        Check 0 'Dry run:.*-RunTests' @('test')
        Check 1 'fixture skip=True' @('test','-RunTests')
        Check 0 ([regex]::Escape("fixture destination=$out")) @('package','-Destination',$out,'-WritePackages')
    }
    "PASS: $cases CLI checks; synthetic files and isolated dispatch only."
} finally {
    Pop-Location
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
exit 0
