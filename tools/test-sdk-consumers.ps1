#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path $PSScriptRoot
$inputs = Get-Content -LiteralPath "$repo/src/inputs.json" -Raw | ConvertFrom-Json
if (($inputs.shared -join ',') -cne 'LICENSE,NOTICE.md') { throw 'Expected both distribution notices.' }

function Copy-Inputs($target, $files) {
    foreach ($file in ($inputs.shared + $files)) {
        if ($file -cnotmatch '^(LICENSE|NOTICE\.md|src/(Directory\.Build\.props|NuGet\.Config|(LocalPipeline|SearchAdapter|javascript)/[A-Za-z-]+\.(cs|csproj|mjs)))$') {
            throw "Unexpected source path: $file"
        }
        $destination = Join-Path $target $file
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $destination)
        Copy-Item -LiteralPath "$repo/$file" -Destination $destination
    }
}

$root = Join-Path ([IO.Path]::GetTempPath()) "sdk-consumers-$([guid]::NewGuid())"
$settings = @{
    DOTNET_CLI_HOME = "$root/home"
    DOTNET_CLI_TELEMETRY_OPTOUT = '1'
    DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE = 'true'
    DOTNET_GENERATE_ASPNET_CERTIFICATE = 'false'
    DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = 'false'
    NUGET_PACKAGES = "$root/packages"
}
$prior = @{}
$null = New-Item -ItemType Directory -Path $root
try {
    foreach ($key in $settings.Keys) {
        $prior[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $settings[$key])
    }
    Copy-Inputs "$root/dotnet" $inputs.dotnet
    Copy-Inputs "$root/node" $inputs.javascript
    $app = New-Item -ItemType Directory -Path "$root/dotnet/src/Consumer"
    Push-Location -LiteralPath $app.FullName
    try {
        @'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><OutputType>Exe</OutputType></PropertyGroup>
  <ItemGroup><ProjectReference Include="../LocalPipeline/LocalPipeline.csproj" /></ItemGroup>
</Project>
'@ | Set-Content Consumer.csproj
        @'
using LocalPipeline;

static void Check(bool ok, string label)
{
    if (!ok) throw new Exception(label);
}

var row = new Passage("date", "Date not approved.");
var start = new SearchSnapshot("q1", "reader", "v1", [row]);
var live = start;
SearchSnapshot Current() => live;
Check(PassageSearch.Find("APPROVED", start, Current) == row, "hit");
Check(PassageSearch.Find("budget", start, Current) is null, "miss");
try {
    PassageSearch.Find("date", start, Current, _ => [1], 2);
    throw new Exception("accepted invalid threshold");
} catch (ArgumentOutOfRangeException) { }
try {
    PassageSearch.Find("date", start, Current, _ => throw new InvalidDataException(), 1);
    throw new Exception("lost provider failure");
} catch (InvalidDataException) { }
using var stop = new CancellationTokenSource();
try {
    PassageSearch.Find("date", start, Current, _ => { stop.Cancel(); return [1]; }, 1, stop.Token);
    throw new Exception("ignored cancellation");
} catch (OperationCanceledException e) when (e.CancellationToken == stop.Token) { }
int calls = 0;
var revoked = PassageSearch.Find("date", start, Current, _ => {
    calls++;
    live = start with { Passages = [] };
    return [1];
}, 1);
Check(calls == 1 && revoked is null, "revocation during encoding");

var photo = new CaptionRequest("a", "reader", "clock", "v1");
var state = new CaptionState(photo, true, "Round clock");
var preview = await CaptionReview.SuggestAsync(photo, () => state,
    (_, _) => Task.FromResult(new CaptionResult(CaptionStatus.Complete, " A clock ")));
Check(preview is { IsManual: false, Text: "A clock" } && CaptionReview.CanDisplay(preview, state), "generated");
state = state with { Allowed = false };
Check(!CaptionReview.CanDisplay(preview, state), "revoked preview");
photo = photo with { RequestId = "b" };
state = state with { Request = photo, Allowed = true };
preview = await CaptionReview.SuggestAsync(photo, () => state,
    (_, _) => Task.FromResult(new CaptionResult(CaptionStatus.Unavailable)));
Check(preview is { IsManual: true, Text: "Round clock" } && CaptionReview.CanDisplay(preview, state), "manual");
photo = photo with { RequestId = "c" };
state = state with { Request = photo };
Check(!CaptionReview.CanDisplay(preview, state), "superseded preview");
Check(await CaptionReview.SuggestAsync(photo, () => state, (_, _) => throw new InvalidDataException()) is null,
    "failure must not use manual text");
'@ | Set-Content Program.cs
        if ((dotnet --version | Select-Object -Last 1) -notmatch '^11\.') { throw 'Select a local .NET 11 SDK.' }
        dotnet restore Consumer.csproj --configfile ../NuGet.Config --disable-build-servers
        if ($LASTEXITCODE) { throw 'Offline consumer restore failed' }
        dotnet build Consumer.csproj -c Release --no-restore --disable-build-servers -warnaserror
        if ($LASTEXITCODE) { throw 'Consumer build failed' }
        dotnet ./bin/Release/net11.0/Consumer.dll
        if ($LASTEXITCODE) { throw '.NET consumer failed' }
        'PASS: .NET consumer search, errors and caption review'
    } finally { Pop-Location }

    Push-Location -LiteralPath "$root/node"
    try {
        @'
import assert from 'node:assert/strict';
import { search } from './src/javascript/search.mjs';
import { createCaptionSession } from './src/javascript/captions.mjs';

const row = { id: 'date', text: 'Date not approved.' };
const start = { requestId: 'q1', account: 'reader', revision: 'v1', passages: [row] };
let live = start;
const current = () => live;
assert.deepEqual(await search('APPROVED', start, current), row);
assert.equal(await search('budget', start, current), null);
await assert.rejects(search('date', start, current, { encode: () => [1], minimum: 2 }), TypeError);
const fail = () => { throw new Error('synthetic failure'); };
await assert.rejects(search('date', start, current, { encode: fail, minimum: 1 }), { message: 'Search failed' });
const stop = new AbortController();
await assert.rejects(search('date', start, current, {
  encode() { stop.abort(); return [1]; }, signal: stop.signal, minimum: 1
}), { name: 'AbortError' });
let calls = 0;
assert.equal(await search('date', start, current, {
  encode() { calls++; live = { ...start, passages: [] }; return [1]; }, minimum: 1
}), null);
assert.equal(calls, 1);

const photo = { account: 'reader', item: 'clock', revision: 'v1' };
let state = { ...photo, allowed: true, manual: 'Round clock' };
let preview;
let describe = () => ({ status: 'ok', caption: ' A clock ' });
const session = createCaptionSession({
  current: () => state, describe: () => describe(), publish: value => { preview = value; }
});
assert.equal(await session.request(photo), 'shown');
assert.equal(preview.source, 'generated');
assert.equal(preview.caption, 'A clock');
state = { ...state, allowed: false };
session.cancel();
assert.equal(preview, null);
assert.equal(await session.request(photo), 'blank');
state = { ...state, allowed: true };
describe = () => ({ status: 'unavailable' });
assert.equal(await session.request(photo), 'shown');
assert.equal(preview.source, 'manual');
assert.equal(preview.caption, 'Round clock');
describe = fail;
assert.equal(await session.request(photo), 'blank');
assert.equal(preview, null);
describe = async () => ({ status: 'ok', caption: 'Late' });
const pending = session.request(photo);
session.dispose();
assert.equal(await pending, 'cancelled');
assert.equal(await session.request(photo), 'cancelled');
assert.equal(preview, null);
'@ | Set-Content consumer.mjs
        node ./consumer.mjs
        if ($LASTEXITCODE) { throw 'Node consumer failed' }
        'PASS: Node consumer search, errors and caption review'
    } finally { Pop-Location }
} finally {
    foreach ($key in $prior.Keys) { [Environment]::SetEnvironmentVariable($key, $prior[$key]) }
    Remove-Item -LiteralPath $root -Recurse -Force
}
