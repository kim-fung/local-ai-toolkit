#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot
$scratch=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/cli test $([guid]::NewGuid())"
$copy=Join-Path $scratch 'checkout'
$data=Join-Path $scratch 'fixtures'
$out=Join-Path $scratch 'packages'
$cli=Join-Path $repo 'wlai.ps1'
$cases=0
function Check([int]$Status,[string]$Pattern,[string[]]$Tokens) {
    $lines=& pwsh -NoProfile -NonInteractive -File $cli @Tokens 2>&1
    if ($LASTEXITCODE -ne $Status -or ($lines -join "`n") -notmatch $Pattern) {
        throw "Unexpected status $LASTEXITCODE or output for [$Tokens]: $lines"
    }
    $script:cases++
}

New-Item -ItemType Directory -Path $data | Out-Null
Push-Location -LiteralPath $scratch
try {
    Check 0 'No downloads' @()
    Check 0 'RunBenchmark' @('help')
    Check 0 'minilm-avx2.onnx' @('models','list')
    Check 0 'search: MiniLM' @('examples','list')
    Check 0 'No service' @('guide','-Goal','chat')
    Check 0 'without weights' @('guide','-Goal','search')
    Check 2 'guide -Goal' @('guide')
    Check 0 'Dry run:.*-RunLocal' @('examples','run','qwen','-Model','Hybrid')
    Check 0 'Dry run:.*-RunLocal' @('examples','run','documents','-Model','Lexical')
    Check 0 'Dry run:.*-RunLocal' @('benchmark','local','-Directory',$data)
    Check 1 'Missing:' @('models','verify','vision','-Directory',$data)
    Check 0 'synthetic-only' @('benchmark','-RunBenchmark')
    if ($IsWindows) {
        Check 0 'Dry run:' @('install','-Project',$data,'-HostName','Codex')
        Check 1 'not installed' @('doctor','-Project',$data,'-HostName','Codex')
    }
    if (Get-ChildItem -LiteralPath $data -Force) { throw 'Read-only commands wrote project files' }

    # Isolate every execution grant. Never recurse into test-all or load a runtime.
    $assets=Join-Path $copy 'examples/pretrained'
    New-Item -ItemType Directory -Path $assets,"$copy/tools" | Out-Null
    Copy-Item -LiteralPath $cli -Destination $copy
    $cli=Join-Path $copy 'wlai.ps1'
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
    [IO.File]::WriteAllText("$data/vocab.txt",'bad')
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
    foreach ($name in 'install','update','uninstall','rollback') {
        Check 0 "fixture $name Claude sample True" @($name,'-Project',$data,'-HostName','Claude','-Skill','sample','-Apply')
    }
    Check 0 'Dry run:.*-RunTests' @('test')
    Check 1 'fixture skip=True' @('test','-RunTests')
    Check 0 'Dry run:.*-RunBenchmark' @('benchmark')
    Check 0 'Dry run:.*-WritePackages' @('package','-Destination',$out)
    if (Test-Path -LiteralPath $out) { throw 'Package preview created output' }
    Check 0 ([regex]::Escape("fixture destination=$out")) @('package','-Destination',$out,'-WritePackages')
    Check 1 'already exists' @('package','-Destination',$data,'-WritePackages')

    foreach ($bad in @(
        @('guide','-Apply'), @('guide','-Goal','other'), @('examples','run','qwen','-Model','FP32','-RunLocal'),
        @('examples','run','qwen','-RunLocal'), @('examples','run','documents','-Model','Small'),
        @('benchmark','local','-Directory',$data,'-RunBenchmark'), @('examples','run','qwen','-Model','Small','-Run'),
        @('help','-Apply'), @('test','-RunLocal'), @('install','-Apply'),
        @('install','-Project','-Apply','-HostName','Codex'),
        @('doctor','-Project',$data,'-HostName','Codex','-Apply'),
        @('install','-Project',$data,'-HostName','Codex','-App'),
        @('models','verify','search','-Directory',$data,'-Download'),
        @('models','list','-Directory',$data), @('examples','run','compact','-RunLocal'),
        @('examples','run','vision','-Directory',$data,'-RunLocal','-ImageFile','input.ppm'),
        @('examples','run','search','-Directory',$data,'-RunLocal','-Ask'),
        @('benchmark','-RunBenchmark','-runbenchmark'), @('package','-Destination',$out,'-Apply')
    )) { Check 2 'USAGE:' $bad }
    "PASS: $cases CLI checks; synthetic files and isolated dispatch only."
} finally {
    Pop-Location
    Remove-Item -LiteralPath $scratch -Recurse -Force
}
exit 0
