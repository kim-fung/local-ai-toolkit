#Requires -Version 7.4
# Checks the C# and JavaScript local server code against a made-up server on this PC. Needs Node.js.
$ErrorActionPreference='Stop'
$folder="$(Split-Path $PSScriptRoot)/src/LocalServer"
node --test "$folder/local-server.test.mjs"
if ($LASTEXITCODE) { throw 'JavaScript local server checks failed' }

Add-Type -LiteralPath "$folder/LocalServer.cs" -WarningAction SilentlyContinue
$start=[Diagnostics.ProcessStartInfo]::new((Get-Command node -CommandType Application | Select-Object -First 1).Source)
$start.ArgumentList.Add("$folder/fake-server.mjs"); $start.RedirectStandardOutput=$true; $start.UseShellExecute=$false
$fake=[Diagnostics.Process]::Start($start)
$cases=0
function Expect-Failure([scriptblock]$Action,[string]$Type) {
    try { $null=& $Action } catch {
        $e=$_.Exception; while ($e.InnerException -and $e.GetType().Name -cne $Type) { $e=$e.InnerException }
        if ($e.GetType().Name -cne $Type) { throw "Expected $Type, got $($e.GetType().Name): $($e.Message)" }
        $script:cases++; return
    }
    throw "Expected $Type"
}
try {
    $port=[int]$fake.StandardOutput.ReadLine()
    $none=[Threading.CancellationToken]::None
    $server=[Lait.Integration.LocalServer]::new($port)
    if ('good' -notin $server.ListAsync($none).GetAwaiter().GetResult()) { throw 'Model list' }
    $caf=[string][char]0xE9
    if ($server.AskAsync('good',"Caf$caf`?",$none).GetAwaiter().GetResult() -cne "1 user false: Caf$caf`?") { throw 'Reply' }
    $cases+=2
    if ($server.AskAsync('pair','hi',$none).GetAwaiter().GetResult() -ne 'any version') { throw 'Version of a plain name' }
    if ($server.AskAsync('fits','hi',$none).GetAwaiter().GetResult() -ne 'from all of it') { throw 'Long text within the limit' }
    foreach ($model in 'unlisted','other-app') { if ($server.AskAsync($model,'hi',$none).GetAwaiter().GetResult() -ne 'not checked') { throw 'An answer that cannot be checked' } }
    foreach ($model in 'cut','empty','odd','broken','huge','swapped','pair@q4_k_m','dropped','dropped-small','long-ollama','long-lm') { Expect-Failure { $server.AskAsync($model,'hi',$none).GetAwaiter().GetResult() } 'InvalidDataException' }
    try { $null=$server.AskAsync('long-lm','hi',$none).GetAwaiter().GetResult() } catch { if ("$_" -notmatch 'limit of 32768 tokens') { throw } ; $cases++ }
    foreach ($model in 'moved','fails') { Expect-Failure { $server.AskAsync($model,'hi',$none).GetAwaiter().GetResult() } 'HttpRequestException' }
    if ((Invoke-RestMethod "http://127.0.0.1:$port/hits").hits -ne 0) { throw 'Followed a redirect' }
    foreach ($model in 'unknown','big:120b-cloud') { Expect-Failure { $server.AskAsync($model,'hi',$none).GetAwaiter().GetResult() } 'InvalidOperationException' }
    Expect-Failure { $server.AskAsync('good',' ',$none).GetAwaiter().GetResult() } 'ArgumentException'
    Expect-Failure { [Lait.Integration.LocalServer]::new(0) } 'ArgumentOutOfRangeException'
    $stop=[Threading.CancellationTokenSource]::new(300)
    Expect-Failure { $server.AskAsync('slow','hi',$stop.Token).GetAwaiter().GetResult() } 'TaskCanceledException'
    $quick=[Lait.Integration.LocalServer]::new($port,[TimeSpan]::FromMilliseconds(300))
    Expect-Failure { $quick.AskAsync('slow','hi',$none).GetAwaiter().GetResult() } 'TimeoutException'
    Expect-Failure { [Lait.Integration.LocalServer]::new($port,[TimeSpan]::Zero) } 'ArgumentOutOfRangeException'
    $quick.Dispose(); $server.Dispose()
    "PASS: JavaScript checks and $cases C# local server checks with a made-up server. No Ollama or LM Studio was used."
} finally { if (!$fake.HasExited) { $fake.Kill() }; $fake.Dispose() }
