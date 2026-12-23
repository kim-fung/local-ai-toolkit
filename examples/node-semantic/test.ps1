#Requires -Version 7.0
$ErrorActionPreference='Stop'
function Block($reason) { Write-Output "BLOCKED: $reason"; exit 2 }
$RunLocal=$false
$explicit=$false
for ($i=0; $i -lt $args.Count; $i++) {
    if ($args[$i] -eq '-RunLocal' -and !$RunLocal) { $RunLocal=$true }
    elseif ($args[$i] -eq '-Directory' -and !$explicit -and $i+1 -lt $args.Count) {
        $explicit=$true
        $Directory=$args[++$i]
    } else { Block 'use -RunLocal and optional -Directory PATH' }
}
if ($explicit -and !$RunLocal) { Block '-Directory requires -RunLocal' }
if ($explicit -and ($Directory -notmatch '\A[A-Za-z]:[\\/].+' -or
    $Directory.Substring(2) -match '[:*?"<>|\x00-\x1f~]|[. ]([\\/]|$)')) {
    Block 'expected an existing absolute local directory'
}
& node "$PSScriptRoot/check.cjs"
if ($LASTEXITCODE -or !$RunLocal) { exit $LASTEXITCODE }
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { Block 'Windows x64 required' }
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
try {
    $base=Resolve-AssetRoot (Join-Path $env:TEMP 'local-ai-toolkit')
    if (!$explicit) { $Directory="$base/models" }
    $pack=Resolve-AssetRoot $Directory
    if (![IO.Directory]::Exists($pack)) { Block 'expected an existing absolute local directory' }
} catch { Block 'unsafe or unavailable local directory' }
try {
    # Reject either unsafe companion before hashing or staging any payload.
    $items=Select-Assets Retrieval
    foreach ($item in $items) {
        $role=if ($item.name -eq 'minilm.onnx') { 'graph' } else { 'vocabulary' }
        $file=Get-Item -LiteralPath (Join-Path $pack $item.name) -Force -ErrorAction SilentlyContinue
        if (!$file) { Block "missing ${role}: $($item.name)" }
        if ($file.PSIsContainer -or ([int]$file.Attributes -band 0x441400) -or $file.LinkType) {
            Block "unsafe asset: $($item.name)"
        }
        if ($file.Length -ne $item.bytes) { Block "size mismatch: $($item.name)" }
    }
    $session=[guid]::NewGuid().ToString()
    $work=Join-Path $base "node-semantic-$session"
    Assert-LocalRuntimePath $work
    New-Item -ItemType Directory -Path $work | Out-Null
} catch { Block 'cannot prepare approved assets or temporary storage' }
try {
    foreach ($item in $items) {
        $source=Join-Path $pack $item.name
        $copy=Join-Path $work $item.name
        try {
            Assert-Asset $item $source
            [IO.File]::Copy($source,$copy,$false)
            Assert-Asset $item $copy
        } catch {
            if ($_.Exception.Message -like 'Wrong digest:*') { Block "digest mismatch: $($item.name)" }
            if ($_.Exception.Message -like 'Wrong type or size:*') { Block "type or size mismatch: $($item.name)" }
            Block "cannot verify or stage: $($item.name)"
        }
    }
    # Invoke-CachedRuntime exits its script after running the compiled entry point.
    try { & "$PSScriptRoot/compile.ps1" -RunLocal -Session $session 2>$null }
    catch { Block 'local runtime unavailable' }
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    & node "$PSScriptRoot/check.cjs" --local $session
    exit $LASTEXITCODE
} finally {
    try { Remove-Item -LiteralPath $work -Recurse -Force }
    catch { Block 'temporary cleanup failed' }
}
