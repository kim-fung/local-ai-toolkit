#Requires -Version 7.0
param([switch]$BuildFixtures,[switch]$RunLocal)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path $PSScriptRoot
$cli=Join-Path $repo 'winai.ps1'
$scratch=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/i-$([guid]::NewGuid().ToString('N').Substring(0,12))"
$null=New-Item -ItemType Directory -Path $scratch
$count=0
function Test-RealEncoder([string]$Adapter) {
    function Block($reason) { throw "Local inference blocked: $reason" }
    . "$repo/examples/pretrained/assets.ps1"
    . "$repo/examples/ort-runtime.ps1"
    $pack=Resolve-AssetRoot (Join-Path $env:TEMP 'windows-local-ai/models')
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
using WinAi.Integration;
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
        if ($tokens -contains '--undo' -and ($output -match 'Import find|Call WinAi' -or $output -notmatch 'Move WinAiSearch/ to:')) { throw 'Wrong undo instructions' }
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
            if ($withAdapter) { $options+='-p:DefineConstants=WINAI' }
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
  const {find} = await import('./WinAiSearch/local-search.mjs');
  assert.equal(await find('wing', pages), 0);
  assert.equal(await find('missing', pages), null);
  const encode = s => s === pages[0] ? [1,0] : [0,1];
  assert.equal(await find('steps', pages, {encode, minimum: .9}), 1);
  assert.equal(await find('stairs EAST', pages), 1);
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
#if WINAI
if (WinAi.Integration.LocalSearch.Find("wing", pages) != 0 || WinAi.Integration.LocalSearch.Find("missing", pages) != null) throw new Exception();
double[] Encode(string s) => s == pages[0] ? new double[]{1,0} : new double[]{0,1};
if (WinAi.Integration.LocalSearch.Find("steps", pages, Encode, .9) != 1) throw new Exception();
if (WinAi.Integration.LocalSearch.Find("stairs EAST", pages) != 1) throw new Exception();
if (WinAi.Integration.LocalSearch.Find("same", pages, s => new double[]{1,1}, 1) != 0) throw new Exception();
if (WinAi.Integration.LocalSearch.Find("q", pages, s => s=="q" ? new double[]{1,0} : new double[]{0,1}, .5) != null) throw new Exception();
try { WinAi.Integration.LocalSearch.Find("q", pages, s => s=="q" ? new double[]{1} : new double[]{1,1}, .5); throw new Exception(); } catch (ArgumentException) {}
try { WinAi.Integration.LocalSearch.Find("x", pages, s => new double[]{0,0}, .9); throw new Exception(); } catch (ArgumentException) {}
using var stop = new CancellationTokenSource();
try { WinAi.Integration.LocalSearch.Find("x", pages, s => { if (s==pages[1]) stop.Cancel(); return Encode(s); }, .9, stop.Token); throw new Exception(); } catch (OperationCanceledException) {}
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
        if (!$id -or (Test-Path -LiteralPath "$dir/WinAiSearch")) { throw 'Unexpected preview' }
        $apply=$change+'--apply'+'--expected-plan'+$id
        [IO.File]::AppendAllText($manifest,"`n")
        Check 1 'Stale' $apply
        [IO.File]::WriteAllText($manifest,$contents)
        Run-App $language $dir $false
        Check 0 'Added the search adapter' $apply
        Check 1 'already exists' $apply
        Run-App $language $dir $true
        if ($RunLocal -and $language -eq 'dotnet') { Test-RealEncoder "$dir/WinAiSearch/$leaf" }
        $undo=Check 0 $plan ($change+'--undo'+'--plan')
        Check 1 'Stale' ($apply+'--undo')
        $file="$dir/WinAiSearch/$leaf"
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
            if (!(Test-Path -LiteralPath "$dir-winai-removed-$n/$leaf")) { throw 'Missing retained backup' }
        }
        Run-App $language $dir $false
        if ([IO.File]::ReadAllText($caller) -cne $program -or [IO.File]::ReadAllText($manifest) -cne $contents -or (Test-Path -LiteralPath "$dir/WinAiSearch")) { throw 'Incumbent changed' }
    }
    $fixture="$scratch/dotnet reader"
    [IO.File]::WriteAllText("$fixture/Reader.csproj",'<!DOCTYPE Project [<!ENTITY a "PRIVATE-CANARY">]><Project/>')
    Check 1 'Cannot parse' @('analyze','--project',$fixture,'--inspect-project')
    [IO.File]::WriteAllText("$fixture/package.json",'{}')
    Check 1 'exactly one' @('plan','search','--project',$fixture,'--inspect-project')
    "PASS: $count integration checks; disposable builds: $BuildFixtures"
} finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
