#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$repo = Split-Path $PSScriptRoot
$inputs = Get-Content -LiteralPath "$repo/src/inputs.json" -Raw | ConvertFrom-Json
if (($inputs.shared -join ',') -cne 'LICENSE,NOTICE.md') { throw 'Expected both distribution notices.' }

function Copy-Inputs($target, $files) {
    foreach ($file in ($inputs.shared + $files)) {
        if ($file -cnotmatch '^(LICENSE|NOTICE\.md|src/(Directory\.Build\.props|NuGet\.Config|MediaAdapters/LocalEmbeddings\.cs|(LocalPipeline|SearchAdapter|javascript)/[A-Za-z-]+\.(cs|csproj|mjs)))$') {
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
  <ItemGroup><Compile Include="../MediaAdapters/LocalEmbeddings.cs" /></ItemGroup>
</Project>
'@ | Set-Content Consumer.csproj
        @'
using LocalPipeline;
using WinAi.Integration;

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

var parking = new Passage("parking", "Charging in garage.");
live = start = start with { Passages = [row, parking] };
async Task<float[]> Provider(string text, CancellationToken token)
{
    calls++;
    await Task.Yield();
    token.ThrowIfCancellationRequested();
    return text == "recharge" || text == parking.Text ? [1, 0] :
        text == row.Text ? [0, 1] : [-1, 0];
}
Func<string, CancellationToken, Task<float[]>>? provider = Provider;
async Task<float[]> Encode(string text, CancellationToken token)
{
    var result = await LocalEmbeddings.EmbedAsync(text, 2, provider, token);
    return result.Value ?? throw new NotSupportedException();
}
Task<Passage?> Search(string query = "date", double minimum = 1, CancellationToken token = default) =>
    PassageSearch.FindSemanticAsync(query, start, Current, Encode, minimum, token);

Check(await Search(" recharge ") == parking, "semantic best hit at inclusive threshold");
Check(await Search() is null, "semantic miss must not retry matching keyword");
calls = 0;
foreach (var floor in new[] { double.NaN, double.PositiveInfinity, -1.1, 1.1 }) {
    try {
        await Search(minimum: floor);
        throw new Exception("accepted invalid semantic threshold");
    } catch (ArgumentOutOfRangeException) { }
}
Check(calls == 0, "validated before provider");
foreach (var bad in new float[][] { null!, [], [0, 0], [float.NaN, 1], [1, float.PositiveInfinity], [1], new float[8193] }) {
    try {
        await PassageSearch.FindSemanticAsync("date", start, Current,
            (text, _) => Task.FromResult<float[]>(text == "date" ? [0, 1] : bad), 1);
        throw new Exception("accepted invalid candidate vector");
    } catch (ArgumentException) { }
}
provider = null;
try {
    await Search();
    throw new Exception("retried unsupported provider");
} catch (NotSupportedException) { }
provider = (_, _) => throw new InvalidDataException();
try {
    await Search();
    throw new Exception("lost semantic provider failure");
} catch (InvalidDataException) { }

using var cancel = new CancellationTokenSource();
var pending = new TaskCompletionSource<float[]>(TaskCreationOptions.RunContinuationsAsynchronously);
provider = (_, token) => {
    Check(token == cancel.Token, "provider token");
    return pending.Task;
};
var request = Search(token: cancel.Token);
Check(!request.IsCompleted, "expected pending provider");
cancel.Cancel();
pending.SetException(new InvalidDataException());
try {
    await request;
    throw new Exception("ignored in-flight cancellation");
} catch (OperationCanceledException e) when (e.CancellationToken == cancel.Token) { }

foreach (var stale in new[] { start with { Passages = [parking] }, start with { Account = "other" },
    start with { Revision = "v2" }, start with { RequestId = "q2" } }) {
    foreach (int revokeAt in new[] { 1, 2, 3 }) {
        calls = 0;
        live = start;
        provider = async (text, token) => {
            var vector = await Provider(text, token);
            if (calls == revokeAt) live = stale;
            return vector;
        };
        Check(await Search("recharge") is null && calls == revokeAt, "stale request disclosed text or hit");
    }
}

// Hold the query until search has suspended, independent of thread-pool timing.
live = start;
calls = 0;
var context = new CallbackContext();
var release = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
provider = async (text, token) => {
    await release.Task;
    return await Provider(text, token); // Yields even after the gate opens.
};
int reads = 0;
var previous = SynchronizationContext.Current;
SynchronizationContext.SetSynchronizationContext(context);
try {
    request = PassageSearch.FindSemanticAsync("recharge", start, () => {
        Check(SynchronizationContext.Current == context, "current left caller context");
        reads++;
        return live;
    }, (text, token) => {
        Check(SynchronizationContext.Current == context, "encode left caller context");
        return Encode(text, token);
    }, 1);
    Check(!request.IsCompleted, "query did not suspend");
} finally { SynchronizationContext.SetSynchronizationContext(previous); }
release.SetResult(true);
Check(await request == parking && calls == 3 && reads >= 4, "missing contextual callbacks");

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

sealed class CallbackContext : SynchronizationContext
{
    public override void Post(SendOrPostCallback callback, object? state) => base.Post(value => {
        var previous = Current;
        SetSynchronizationContext(this);
        try { callback(value); }
        finally { SetSynchronizationContext(previous); }
    }, state);
}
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
