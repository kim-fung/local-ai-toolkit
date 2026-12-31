#Requires -Version 7.0
param([switch]$BuildFixtures,[switch]$RunLocal)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path $PSScriptRoot
$cli=Join-Path $repo 'lait.ps1'
. "$PSScriptRoot/starter.ps1"
. "$PSScriptRoot/inspect-project.ps1"
. "$PSScriptRoot/integration.ps1"
function Reject-Usage([string]$Reason) { throw $Reason }
$scratch=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/i-$([guid]::NewGuid().ToString('N').Substring(0,12))"
$null=New-Item -ItemType Directory -Path $scratch
$count=0
function Test-RealEncoder([string]$Adapter) {
    function Block($reason) { throw "Local inference blocked: $reason" }
    . "$repo/examples/pretrained/assets.ps1"
    . "$repo/examples/ort-runtime.ps1"
    $pack=Resolve-AssetRoot (Join-Path $env:TEMP 'local-ai-toolkit/models')
    $work=Join-Path $scratch 'verified'
    Assert-LocalRuntimePath $work
    [void][IO.Directory]::CreateDirectory($work)
    foreach ($asset in Select-Assets Retrieval) {
        $source=Join-Path $pack $asset.name
        $staged=Join-Path $work $asset.name
        Assert-Asset $asset $source
        [IO.File]::Copy($source,$staged,$false)
        Assert-Asset $asset $staged
    }
    $probe=@'
using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.ML.OnnxRuntime;
using Lait.Integration;
var dir = AppContext.BaseDirectory;
var native = NativeLibrary.Load(Path.Combine(dir, "onnxruntime.dll"));
NativeLibrary.SetDllImportResolver(typeof(OrtEnv).Assembly, (name, _, _) =>
    name is "onnxruntime" or "onnxruntime.dll" ? native : IntPtr.Zero);
var env = OrtEnv.Instance();
env.DisableTelemetryEvents();
if (env.GetVersionString() != "1.28.3") return 2;
using var options = new SessionOptions { IntraOpNumThreads = 2, InterOpNumThreads = 1 };
options.AppendExecutionProvider_CPU();
using var session = new InferenceSession(File.ReadAllBytes(Path.Combine(dir, "minilm.onnx")), options);
var encode = Retrieval.Encoder(session, File.ReadAllLines(Path.Combine(dir, "vocab.txt")));
string[] rows = ["Reserve a conference room by adding its calendar to your meeting invitation.",
    "Electric vehicle charging stations are on the lower level of the parking garage.",
    "Submit itemized receipts for business travel reimbursement within thirty days."];
var query = "Where can I recharge my electric car?";
if (LocalSearch.Find(query, rows) != null) return 1;
if (LocalSearch.Find(query, rows, s => encode(s).Select(x => (double)x).ToArray(), 0.3) != 1) return 1;
Console.WriteLine("PASS: integrated search with real MiniLM returned the parking passage; literal lookup abstained.");
return 0;
'@
    [IO.File]::WriteAllText("$work/Probe.cs",$probe)
    # The shared runner exits its calling script. Isolate it so rollback checks still execute.
    $child=@'
param($Repo,$Adapter)
$ErrorActionPreference='Stop'
function Block($reason) { throw $reason }
. "$Repo/examples/ort-runtime.ps1"
Invoke-CachedRuntime -Work $PSScriptRoot -Sources "$PSScriptRoot/Probe.cs",$Adapter,"$Repo/examples/pretrained/Retrieval.cs"
'@
    [IO.File]::WriteAllText("$work/probe.ps1",$child)
    & "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$work/probe.ps1" $repo $Adapter
    if ($LASTEXITCODE) { throw 'MiniLM adapter probe failed' }
}
function Check($code,$pattern,[string[]]$tokens) {
    $output=(& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli @tokens 2>&1) -join "`n"
    if ($LASTEXITCODE -ne $code -or $output -notmatch $pattern -or $output -match 'PRIVATE-CANARY') { throw "Wrong result for $($tokens[0]) ($LASTEXITCODE)" }
    $script:count++
    if ($pattern -eq 'Plan ID: ([A-F0-9]{64})') {
        if ($tokens -contains '--undo') {
            $name=$tokens[1].Substring(0,1).ToUpperInvariant()+$tokens[1].Substring(1)
            if ($output -match 'Import find|Call Lait' -or !$output.Contains("Move Lait$name/ to:") -or
                !$output.Contains('--integrate --undo --apply --expected-plan ID')) { throw 'Wrong undo instructions' }
        }
        return [regex]::Match($output,$pattern).Groups[1].Value
    }
}
function Run-App($language,$folder,$withAdapter) {
    if (!$BuildFixtures) { return }
    Push-Location -LiteralPath $folder
    try {
        if ($language -eq 'node') {
            $mode=if ($withAdapter) { 'active' } else { 'base' }
            $output=node main.mjs $mode
        } else {
            $options=@('build','Reader.csproj','-c','Release','--disable-build-servers','--no-incremental')
            if ($withAdapter) { $options+='-p:DefineConstants=LAIT' }
            $log=dotnet @options
            if ($LASTEXITCODE) { throw ($log -join "`n") }
            $output=dotnet bin/Release/net11.0/Reader.dll
        }
        $expected=if ($withAdapter) { 'reader + local search OK' } else { 'reader OK' }
        if ($LASTEXITCODE -or $output -cne $expected) { throw "$language consumer failure: $output" }
        "${language}: $output"
    } finally { Pop-Location }
}
$plan='Plan ID: ([A-F0-9]{64})'
try {
    $env:DOTNET_CLI_TELEMETRY_OPTOUT='1'
    $env:DOTNET_CLI_HOME=$scratch
    $env:DOTNET_GENERATE_ASPNET_CERTIFICATE='false'
    $env:DOTNET_ADD_GLOBAL_TOOLS_TO_PATH='false'
    $env:DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE='true'
    Check 0 'no project access' @('plan','search','--project',"$scratch/missing")
    foreach ($language in 'node','dotnet') {
        $dir=(New-Item -ItemType Directory -Path "$scratch/$language reader").FullName
        if ($language -eq 'node') {
            $manifest="$dir/package.json"; $caller="$dir/main.mjs"; $leaf='local-search.mjs'
            $contents='{"name":"PRIVATE-CANARY","devDependencies":{"electron":"31"},"dependencies":{"ollama":"1"},"scripts":{"test":"exit 1"}}'
            $program=@'
import assert from 'node:assert/strict';
const pages = ['West wing', 'East stairs'];
assert.equal(pages[0], 'West wing');
if (process.argv[2] === 'active') {
  const {find} = await import('./LaitSearch/local-search.mjs');
  assert.equal(await find('wing', pages), 0);
  assert.equal(await find('missing', pages), null);
  const encode = s => s === pages[0] ? [1,0] : [0,1];
  assert.equal(await find('steps', pages, {encode, minimum: .9}), 1);
  assert.equal(await find('stairs EAST', pages), 1);
  assert.equal(await find('οσ', ['ΟΣ']), 0);
  assert.equal(await find('ΟΣ', ['οσ']), 0);
  assert.equal(await find('q', pages, {encode:()=>[1,1], minimum:1}), 0);
  assert.equal(await find('q', pages, {encode:s=>s==='q'?[1,0]:[0,1], minimum:.5}), null);
  await assert.rejects(find('q',pages,{encode:s=>s==='q'?[1]:[1,1],minimum:.1}));
  await assert.rejects(find('q', pages, {encode: () => [0,0], minimum: .9}));
  const stop = new AbortController();
  await assert.rejects(find('q', pages, {encode: s => { if(s===pages[1]) stop.abort(); return [1]; }, minimum: .1, signal:stop.signal}));
  console.log('reader + local search OK');
} else console.log('reader OK');
'@
        } else {
            $manifest="$dir/Reader.csproj"; $caller="$dir/Program.cs"; $leaf='LocalSearch.cs'
            $contents='<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><TargetFramework>net11.0</TargetFramework><OutputType>Exe</OutputType><TreatWarningsAsErrors>true</TreatWarningsAsErrors><GenerateDocumentationFile>true</GenerateDocumentationFile><NuGetAudit>false</NuGetAudit><RestoreSources>$(MSBuildProjectDirectory)</RestoreSources></PropertyGroup></Project>'
            $program=@'
using System;
using System.Threading;
string[] pages = { "West wing", "East stairs" };
if (pages[0] != "West wing") throw new Exception();
#if LAIT
if (Lait.Integration.LocalSearch.Find("wing", pages) != 0 || Lait.Integration.LocalSearch.Find("missing", pages) != null) throw new Exception();
double[] Encode(string s) => s == pages[0] ? new double[]{1,0} : new double[]{0,1};
if (Lait.Integration.LocalSearch.Find("steps", pages, Encode, .9) != 1) throw new Exception();
if (Lait.Integration.LocalSearch.Find("stairs EAST", pages) != 1) throw new Exception();
if (Lait.Integration.LocalSearch.Find("οσ", new[]{"ΟΣ"}) != 0 || Lait.Integration.LocalSearch.Find("ΟΣ", new[]{"οσ"}) != 0) throw new Exception();
if (Lait.Integration.LocalSearch.Find("same", pages, s => new double[]{1,1}, 1) != 0) throw new Exception();
if (Lait.Integration.LocalSearch.Find("q", pages, s => s=="q" ? new double[]{1,0} : new double[]{0,1}, .5) != null) throw new Exception();
try { Lait.Integration.LocalSearch.Find("q", pages, s => s=="q" ? new double[]{1} : new double[]{1,1}, .5); throw new Exception(); } catch (ArgumentException) {}
try { Lait.Integration.LocalSearch.Find("x", pages, s => new double[]{0,0}, .9); throw new Exception(); } catch (ArgumentException) {}
using var stop = new CancellationTokenSource();
try { Lait.Integration.LocalSearch.Find("x", pages, s => { if (s==pages[1]) stop.Cancel(); return Encode(s); }, .9, stop.Token); throw new Exception(); } catch (OperationCanceledException) {}
Console.WriteLine("reader + local search OK");
#else
Console.WriteLine("reader OK");
#endif
'@
        }
        [IO.File]::WriteAllText($manifest,$contents)
        [IO.File]::WriteAllText($caller,$program)
        $analyze=@('analyze','--project',$dir,'--inspect-project')
        $change=@('add','search','--project',$dir,'--integrate')
        Check 0 $(if ($language -eq 'node') {'(?s)Electron.*Ollama'} else {'\.NET.*net11\.0'}) $analyze
        Check 2 'USAGE' ($change+'--apply')
        Check 2 'USAGE' ($change+'--plan'+'--apply')
        Check 2 'USAGE' ($analyze+'--inspect-markers')
        $id=Check 0 $plan ($change+'--plan')
        if (!$id -or (Test-Path -LiteralPath "$dir/LaitSearch")) { throw 'Unexpected preview' }
        $json=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli @change --plan --json | ConvertFrom-Json
        if ($LASTEXITCODE -or $json.planId -cne $id -or $json.change.planId -cne $id -or $json.change.operation -cne 'create' -or
            $null -ne $json.change.backupPath -or $json.change.adapterPath -cne [IO.Path]::GetFullPath("$dir/LaitSearch/$leaf") -or
            $json.change.manifestPath -cne [IO.Path]::GetFullPath($manifest) -or $json.change.manifestSha256 -cne (Get-FileHash -LiteralPath $manifest).Hash -or
            $json.change.adapterSha256 -cne (Get-FileHash -LiteralPath "$repo/src/SearchAdapter/$leaf").Hash) { throw 'Wrong structured creation plan' }
        $count++
        $apply=$change+'--apply'+'--expected-plan'+$id
        [IO.File]::AppendAllText($manifest,"`n")
        Check 1 'Stale' $apply
        [IO.File]::WriteAllText($manifest,$contents)
        Run-App $language $dir $false
        Check 0 'Added the search adapter' $apply
        Check 1 'already exists' $apply
        Run-App $language $dir $true
        if ($RunLocal -and $language -eq 'dotnet') { Test-RealEncoder "$dir/LaitSearch/$leaf" }
        $undo=Check 0 $plan ($change+'--undo'+'--plan')
        $file="$dir/LaitSearch/$leaf"
        $json=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli @change --undo --plan --json | ConvertFrom-Json
        if ($LASTEXITCODE -or $json.planId -cne $undo -or $json.change.operation -cne 'remove' -or
            $json.change.backupPath -cne [IO.Path]::GetFullPath("$dir-lait-removed-1") -or
            $json.change.adapterSha256 -cne (Get-FileHash -LiteralPath $file).Hash -or
            $json.messages -match 'Compare a pinned|Trace the existing provider') { throw 'Wrong structured removal plan' }
        $count++
        Check 1 'Stale' ($apply+'--undo')
        $old=[IO.File]::ReadAllBytes($file)
        [IO.File]::AppendAllText($file,'// personal change')
        $rollback=$change+'--undo'+'--apply'+'--expected-plan'+$undo
        Check 1 'Preserve edits' $rollback
        [IO.File]::WriteAllBytes($file,$old)
        Check 0 'Removed the unchanged adapter' $rollback
        Check 0 'Added the search adapter' $apply
        $next=Check 0 $plan ($change+'--undo'+'--plan')
        if ($next -eq $undo) { throw 'Recovery ID reused' }
        Check 1 'Stale' $rollback
        Check 0 'Removed the unchanged adapter' ($change+'--undo'+'--apply'+'--expected-plan'+$next)
        foreach ($n in 1,2) {
            if (!(Test-Path -LiteralPath "$dir-lait-removed-$n/$leaf")) { throw 'Missing retained backup' }
        }
        # A license-only change must still allow exact pre-notice removals.
        $prefix="/*`n"+[IO.File]::ReadAllText("$repo/LICENSE")+"*/`n`n"
        $current=[IO.File]::ReadAllText("$repo/src/SearchAdapter/$leaf")
        if (!$current.StartsWith($prefix,[StringComparison]::Ordinal)) { throw 'Missing canonical adapter grant' }
        $null=New-Item -ItemType Directory -Path "$dir/LaitSearch"
        [IO.File]::WriteAllText($file,$current.Substring($prefix.Length))
        $legacyHash=(Get-FileHash -LiteralPath $file).Hash
        $legacy=Check 0 $plan ($change+'--undo'+'--plan')
        Check 0 'Legacy adapter' ($change+'--undo'+'--apply'+'--expected-plan'+$legacy)
        if ((Get-FileHash -LiteralPath "$dir-lait-removed-3/$leaf").Hash -cne $legacyHash) { throw 'Legacy backup changed' }
        if ($language -eq 'node') {
            $beforeFold=@'
    const terms = text.toLowerCase().split(/\s+/);
    const hit = passages.findIndex(line => terms.every(t => line.toLowerCase().includes(t)));
'@
            $previous=[regex]::Replace($current,'(?s)    const fold = .*?(?=\n    return hit)', $beforeFold.Replace("`r",''))
            foreach ($variant in $previous,$previous.Substring($prefix.Length)) {
                $null=New-Item -ItemType Directory -Path "$dir/LaitSearch"
                [IO.File]::WriteAllText($file,$variant)
                $prior=Check 0 $plan ($change+'--undo'+'--plan')
                [IO.File]::AppendAllText($file,' ')
                Check 1 'Preserve edits' ($change+'--undo'+'--plan')
                [IO.File]::WriteAllText($file,$variant)
                Check 0 'Legacy adapter' ($change+'--undo'+'--apply'+'--expected-plan'+$prior)
            }
        }
        Run-App $language $dir $false
        if ([IO.File]::ReadAllText($caller) -cne $program -or [IO.File]::ReadAllText($manifest) -cne $contents -or (Test-Path -LiteralPath "$dir/LaitSearch")) { throw 'Incumbent changed' }
        $approved=@{}
        $addedPaths=@{}
        foreach ($goal in 'chat','summarize','knowledge','ocr','extraction','classification','caption','transcription','embeddings') {
            $parameters=@{Action='add';Capability=$goal;Project=$dir;Integrate=$true}
            $preview=(Invoke-Integration @parameters -Plan) -join "`n"
            $hash=[regex]::Match($preview,$plan).Groups[1].Value
            if (!$hash -or $approved.ContainsKey($hash)) { throw 'Duplicate or missing feature plan' }
            $approved[$hash]=$parameters
            if ($goal -eq 'chat') {
                $public=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli add chat --project $dir --integrate --plan --json | ConvertFrom-Json
                if ($LASTEXITCODE -or $public.planId -cne $hash -or !$public.inspected) { throw 'CLI and internal plans differ' }
                Check 1 'Stale' @('add','ocr','--integrate','--project',$dir,'--apply','--expected-plan',$hash)
            }
            $null=Invoke-Integration @parameters -Apply -ExpectedPlan $hash
            $fileName=if ($language -eq 'node') { "local-$goal.mjs" } else { "Local$($goal.Substring(0,1).ToUpperInvariant())$($goal.Substring(1)).cs" }
            $added=Join-Path $dir ("Lait"+$goal.Substring(0,1).ToUpperInvariant()+$goal.Substring(1)+"/$fileName")
            if (!(Test-Path -LiteralPath $added -PathType Leaf)) { throw "Missing $goal" }
            $addedPaths[$goal]=$added
            if ($BuildFixtures -and $language -eq 'node') {
                node --check $added
                if ($LASTEXITCODE) { throw "Invalid $fileName" }
            }
            $count++
        }
        Run-App $language $dir $false
        foreach ($parameters in $approved.Values) {
            $preview=(Invoke-Integration @parameters -Plan -Undo) -join "`n"
            $hash=[regex]::Match($preview,$plan).Groups[1].Value
            if (!$hash) { throw 'Missing undo plan' }
            $backup=[regex]::Match($preview,'Move Lait\w+/ to: (.+?)\. Remove any caller').Groups[1].Value
            $original=$addedPaths[$parameters.Capability]
            $bytes=[IO.File]::ReadAllBytes($original)
            $digest=(Get-FileHash -LiteralPath $original).Hash
            [IO.File]::AppendAllText($original,'// changed by test')
            try {
                $null=Invoke-Integration @parameters -Undo -Apply -ExpectedPlan $hash
                throw 'Unexpected removal'
            } catch { if ($_.Exception.Message -notlike 'Changed integration*') { throw } }
            if (![IO.File]::ReadAllText($original).EndsWith('// changed by test')) { throw 'Lost edit' }
            [IO.File]::WriteAllBytes($original,$bytes)
            $null=Invoke-Integration @parameters -Undo -Apply -ExpectedPlan $hash
            if (!$backup -or (Get-FileHash -LiteralPath (Join-Path $backup (Split-Path $original -Leaf))).Hash -ne $digest) { throw 'Backup bytes differ' }
            $count++
        }
        Run-App $language $dir $false
        if ((Get-ChildItem -LiteralPath $dir -Filter 'Lait*') -or [IO.File]::ReadAllText($caller) -cne $program -or [IO.File]::ReadAllText($manifest) -cne $contents) { throw 'Feature rollback changed incumbent' }
    }
    # One Foundry adapter serves three goals. It shares the preview, stale plan and undo rules.
    $dir="$scratch/dotnet reader"
    $change=@('add','summarize','--project',$dir,'--integrate','--provider','foundry')
    Check 2 'Use --provider foundry' @('add','search','--project',$dir,'--integrate','--provider','foundry','--plan')
    Check 2 'Use --provider foundry' @('add','chat','--project',$dir,'--integrate','--provider','other','--plan')
    Check 2 'Use --provider with' @('add','chat','--project',$dir,'--provider','foundry')
    Check 1 'C# only' @('add','chat','--project',"$scratch/node reader",'--integrate','--provider','foundry','--plan')
    $text=(& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli @change --plan) -join "`n"
    $id=[regex]::Match($text,$plan).Groups[1].Value
    if (!$id -or $text -notmatch 'dotnet add package Microsoft.AI.Foundry.Local --version 2.5.0' -or (Test-Path -LiteralPath "$dir/LaitFoundry")) { throw 'Unexpected Foundry preview' }
    Check 1 'Stale' ($change+'--apply'+'--expected-plan'+('0'*64))
    Check 0 'Added the Foundry Local adapter' ($change+'--apply'+'--expected-plan'+$id)
    if ((Get-FileHash -LiteralPath "$dir/LaitFoundry/LocalFoundry.cs").Hash -cne (Get-FileHash -LiteralPath "$repo/src/FoundryAdapter/LocalFoundry.cs").Hash) { throw 'Wrong Foundry adapter' }
    $undo=[regex]::Match((& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli @change --undo --plan) -join "`n",$plan).Groups[1].Value
    Check 0 'Removed the unchanged adapter' ($change+'--undo'+'--apply'+'--expected-plan'+$undo)
    if (Test-Path -LiteralPath "$dir/LaitFoundry") { throw 'Foundry adapter not removed' }
    # A project made from the Foundry starter already has this file.
    Copy-Item -LiteralPath "$repo/src/FoundryAdapter/LocalFoundry.cs" -Destination $dir
    Check 1 'already has LocalFoundry.cs' ($change+'--plan')
    Remove-Item -LiteralPath "$dir/LocalFoundry.cs"
    $fixture="$scratch/dotnet reader"
    [IO.File]::WriteAllText("$fixture/Reader.csproj",'<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><TargetFramework>net8.0</TargetFramework></PropertyGroup><Choose><When Condition="true"><PropertyGroup><LangVersion>9.0</LangVersion></PropertyGroup></When></Choose></Project>')
    Check 1 'not eligible' @('add','chat','--integrate','--project',$fixture,'--plan')
    $full=(New-Item -ItemType Directory -Path "$scratch/full").FullName
    [IO.File]::WriteAllText("$full/package.json",'{}')
    foreach ($i in 1..511) { [IO.File]::WriteAllText("$full/$i.txt",'') }
    Check 1 'not eligible' @('add','chat','--integrate','--project',$full,'--plan')
    Remove-Item -LiteralPath "$full/511.txt"
    $argsForFull=@('add','chat','--integrate','--project',$full)
    $fullId=Check 0 $plan ($argsForFull+'--plan')
    Check 0 'Added the chat' ($argsForFull+'--apply'+'--expected-plan'+$fullId)
    $fullUndo=Check 0 $plan ($argsForFull+'--undo'+'--plan')
    Check 0 'Removed the unchanged' ($argsForFull+'--undo'+'--apply'+'--expected-plan'+$fullUndo)
    [IO.File]::WriteAllText("$fixture/Reader.csproj",'<!DOCTYPE Project [<!ENTITY a "PRIVATE-CANARY">]><Project/>')
    Check 1 'Cannot parse' @('analyze','--project',$fixture,'--inspect-project')
    [IO.File]::WriteAllText("$fixture/package.json",'{}')
    Check 1 'exactly one' @('plan','search','--project',$fixture,'--inspect-project')
    "PASS: $count integration checks; disposable builds: $BuildFixtures"
} finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
