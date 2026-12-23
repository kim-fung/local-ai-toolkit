#Requires -Version 7.4
[CmdletBinding()]
param([switch]$LocalOnly, [switch]$RunLocal, [string]$ExpectedVersion)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if (!$LocalOnly -or !$RunLocal) { throw 'Review the source first. Require -LocalOnly and -RunLocal for temporary ZIPs and synthetic C# execution.' }
$repo = Split-Path $PSScriptRoot
$builder = Join-Path $PSScriptRoot 'rehearse-source.ps1'
$name = [guid]::NewGuid().ToString('N')
function Expect-Rejection([scriptblock]$Action, $Pattern) {
    try { & $Action | Out-Null }
    catch { if ($_.Exception.Message -match $Pattern) { return }; throw }
    throw "Expected rejection: $Pattern"
}
function Invoke-ExtractedCli {
    $output = @(pwsh -NoProfile -NonInteractive -File "$snapshot/lait.ps1" @args)
    if ($LASTEXITCODE -or $output.Count -ne 1) { throw 'Extracted CLI failed or emitted unexpected output.' }
    $output[0]
}

function Test-ExtractedStarter([string]$Framework) {
    $app = Join-Path $work "$Framework search app"
    $create = @('new','search','--framework',$Framework,'--destination',$app)
    $null = Invoke-ExtractedCli @create
    if (Test-Path -LiteralPath $app) { throw "Preview wrote a $Framework starter." }
    $null = Invoke-ExtractedCli @create --apply
    $validation = Invoke-ExtractedCli validate --project $app
    if (!$validation.StartsWith("Matched $Framework search starter inputs.")) { throw "Unexpected $Framework validation." }
    $reported = @(pwsh -NoProfile -NonInteractive -File (Join-Path $app 'lait.ps1') --version)
    $release = (Get-Content -LiteralPath "$snapshot/plugins/local-ai-toolkit/plugin.json" -Raw | ConvertFrom-Json).version
    if ($LASTEXITCODE -or $reported.Count -ne 1 -or $reported[0] -cne "lait starter $release") {
        throw "Extracted $Framework starter launcher reported an unexpected version."
    }
    foreach ($name in 'LICENSE','NOTICE.md') {
        if ((Get-FileHash -LiteralPath "$app/$name").Hash -cne (Get-FileHash -LiteralPath "$snapshot/$name").Hash) {
            throw "Extracted $Framework starter notice mismatch."
        }
    }
    $file = Join-Path $app 'README.md'
    [IO.File]::AppendAllText($file,"`nLocal change")
    $edited = (Get-FileHash -LiteralPath $file).Hash
    $failure = pwsh -NoProfile -NonInteractive -File "$snapshot/lait.ps1" validate --project $app 2>&1
    if ($LASTEXITCODE -ne 1 -or ($failure -join ' ') -notmatch 'Starter changed: README\.md' -or
        (Get-FileHash -LiteralPath $file).Hash -cne $edited) { throw "Edited $Framework starter was accepted or changed." }
    "PASS: extracted $Framework starter preview, creation, notices, validation and preserved edit."
}

$first = $second = $work = $null
try {
    Expect-Rejection { & $builder -Name $name } 'specify -LocalOnly'
    Expect-Rejection { & $builder -LocalOnly -Name '../outside' } 'not a path'
    $first = & $builder -LocalOnly -Name $name
    Expect-Rejection { & $builder -LocalOnly -Name $name } 'already exists'
    $second = & $builder -LocalOnly -Name "${name}b"
    if ($first.SHA256 -cne $second.SHA256 -or $first.SHA256 -cne (Get-FileHash -LiteralPath $first.Path).Hash -or
        $first.Publication -cne 'blocked') { throw 'Archive changed or publication hold missing.' }

    $work = [IO.Directory]::CreateTempSubdirectory('lait-test-').FullName
    $snapshot = Join-Path $work 'fresh'
    Expand-Archive -LiteralPath $first.Path -DestinationPath $snapshot
    Push-Location -LiteralPath $snapshot
    try {
        if (Test-Path -LiteralPath '.git') { throw 'Unexpected Git metadata.' }
        foreach ($framework in 'dotnet','electron','foundry','winui') { Test-ExtractedStarter $framework }
        & './tools/check-preview.ps1' -ExpectedVersion $ExpectedVersion
        $version = (Get-Content -Raw -LiteralPath './plugins/local-ai-toolkit/plugin.json' | ConvertFrom-Json).version
        if ((Invoke-ExtractedCli --version) -cne "lait $version") { throw 'Version mismatch.' }
        $reported = pwsh -NoProfile -NonInteractive -File "$snapshot/local-ai-toolkit.ps1" --version
        if ($LASTEXITCODE -or $reported -cne "lait $version") { throw 'Broken checkout alias: local-ai-toolkit' }
        $preview = Invoke-ExtractedCli demo --json | ConvertFrom-Json
        if ($preview.status -cne 'preview' -or $preview.verified -isnot [bool] -or $preview.verified) { throw 'Expected demo preview.' }
        $demo = Invoke-ExtractedCli demo --run-local --json | ConvertFrom-Json
        if ($demo.status -cne 'verified' -or $demo.verified -isnot [bool] -or !$demo.verified -or
            $demo.detail -cnotmatch 'garage charging: .*\[notice 2\]' -or $demo.detail -cnotmatch 'swimming pool: No matching notice\.') {
            throw 'Expected synthetic hit and miss.'
        }
        $review = pwsh -NoProfile -NonInteractive -File ./tools/check-distribution.ps1 -Json | ConvertFrom-Json
        $source = @($review.routes | Where-Object route -eq source)
        if ($LASTEXITCODE -ne 2 -or $review.status -cne 'pending-human-review' -or $review.publication -cne 'blocked' -or
            $source.Count -ne 1 -or $source[0].publication -cne 'blocked' -or 'explicit-release-approval' -cnotin $source[0].blockers) {
            throw "Source review invalid or hold changed. $($review.problem)"
        }
        "Publication blocked: $($source[0].blockers -join ', '). Project-wide holds still apply."
    } finally { Pop-Location }

    # Mutate only a disposable local clone, never the caller's index or checkout.
    $fixture = Join-Path $work 'dirty'
    git --no-lazy-fetch clone --quiet --local --no-hardlinks -- $repo $fixture
    if ($LASTEXITCODE) { throw 'Local negative fixture clone failed.' }
    $reject = { & "$fixture/tools/rehearse-source.ps1" -LocalOnly -Name "${name}c" }
    [IO.File]::WriteAllText("$fixture/.git/info/attributes", "NOTICE.md export-ignore`n")
    Expect-Rejection $reject 'Missing: NOTICE.md'
    Remove-Item -LiteralPath "$fixture/.git/info/attributes"
    $extra = Join-Path $fixture 'src/untracked-product.cs'
    [IO.File]::WriteAllText($extra,'fixture')
    Expect-Rejection $reject 'Dirty or incomplete source'
    Remove-Item -LiteralPath $extra
    [IO.File]::AppendAllText("$fixture/NOTICE.md", "fixture`n")
    Expect-Rejection $reject 'Dirty or incomplete source'
    git -C $fixture add -- NOTICE.md
    if ($LASTEXITCODE) { throw 'Could not stage fixture notice.' }
    Expect-Rejection $reject 'Dirty or incomplete source'
    "PASS: $version, $($first.Files) files, SHA256 $($first.SHA256); repeat build, preview, hit/miss, holds and rejection checks."
} finally {
    foreach ($item in $first,$second) { if ($item) { Remove-Item -LiteralPath $item.Path -Force } }
    if ($work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
