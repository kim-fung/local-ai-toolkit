#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$Apply,[switch]$RunLocal)
$ErrorActionPreference='Stop'
if (!$Apply -or !$RunLocal) {Write-Output 'BLOCKED: disposable builds require -Apply and -RunLocal'; exit 2}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {throw 'Requires Windows x64'}
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../document-search/storage.ps1"
. "$PSScriptRoot/pack.ps1"
function Block($reason) {throw $reason}
. "$PSScriptRoot/../ort-runtime.ps1"
$scratch=Resolve-AssetRoot "$(Get-DocumentBase)/synthetic-$([guid]::NewGuid())"
$priorTemp=$env:TEMP
$priorTmp=$env:TMP
$priorTelemetry=$env:DOTNET_CLI_TELEMETRY_OPTOUT
$created=$false
try {
    # A private checkout copy and sibling TEMP keep test pins out of real stores.
    New-Item -ItemType Directory -Path $scratch | Out-Null
    $created=$true
    $env:TEMP=$env:TMP=$scratch
    $env:DOTNET_CLI_TELEMETRY_OPTOUT='1'
    $src="$scratch/repo/examples"
    $base=Get-DocumentBase
    $docs="$base/documents-probe"
    $pointer="$base/packs-probe/current"
    foreach ($path in "$src/model-lifecycle","$src/document-search","$src/pretrained","$base/models",$docs) {
        [void][IO.Directory]::CreateDirectory($path)
    }
    foreach ($file in 'model-lifecycle/run.ps1','model-lifecycle/pack.ps1','model-lifecycle/Validate.cs',
        'document-search/storage.ps1','document-search/Store.cs','document-search/Fixtures.cs','document-search/Search.cs',
        'pretrained/assets.ps1','pretrained/Retrieval.cs','ort-runtime.ps1') {
        [IO.File]::Copy("$PSScriptRoot/../$file","$src/$file")
    }
    $plan=Read-AssetPlan
    $pins=@($plan | Where-Object task -eq Retrieval)
    foreach ($pin in $pins) {
        $bytes=[Text.Encoding]::UTF8.GetBytes("fixture:$($pin.name)")
        [IO.File]::WriteAllBytes("$base/models/$($pin.name)",$bytes)
        $pin.bytes=$bytes.Length
        $pin.sha256=Get-Digest $bytes
    }
    $plan | ConvertTo-Json | Set-Content -LiteralPath "$src/pretrained/assets.json"
    $contract=Get-ContractHash (Get-Encoder 'fp32' $pins)
    $dotnet="$env:ProgramFiles/dotnet"
    $hostExe="$dotnet/dotnet.exe"
    $compiler="$dotnet/sdk/11.0.101/Roslyn/bincore/csc.dll"
    $refs="$dotnet/packs/Microsoft.NETCore.App.Ref/11.0.1/ref/net11.0"
    foreach ($path in $hostExe,$compiler,$refs,"$dotnet/shared/Microsoft.NETCore.App/11.0.1") {Assert-LocalRuntimePath $path}
    $references=Get-ChildItem -LiteralPath $refs -Filter '*.dll' | ForEach-Object {"-r:$($_.FullName)"}
    $sources="$src/document-search"
    $diagnostics=& $hostExe $compiler -nologo -noconfig -nostdlib @references "-out:$scratch/Test.dll" `
        "$PSScriptRoot/Synthetic.cs" "$sources/Fixtures.cs" "$sources/Search.cs" "$sources/Store.cs" 2>&1
    if ($LASTEXITCODE) {throw 'Fixture compilation failed'}
    '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.1"}}}' |
        Set-Content -LiteralPath "$scratch/Test.runtimeconfig.json"
    function Check($Code,$Pattern) {
        $output=& pwsh -NoProfile -NonInteractive -File "$src/model-lifecycle/run.ps1" -Store probe @args 2>&1
        if ($LASTEXITCODE -ne $Code -or ($output -join "`n") -notmatch $Pattern) {throw "Expected $Code and $Pattern"}
    }
    foreach ($step in 'init','revoke') {
        & $hostExe "$scratch/Test.dll" $docs $step $contract 2>$null
        if ($LASTEXITCODE) {throw 'Fixture build failed'}
        if ($step -eq 'revoke') {Check 2 'Obsolete catalog' -Action Status}
        Check 0 'staged=fp32-' -Action Stage -Model FP32 -Apply
        Check 0 'active=fp32-' -Action Activate -Model FP32 -Apply
        if ($step -eq 'init') {Check 0 'rollbackBinding=none' -Action Status}
    }
    $before=(Get-FileHash -LiteralPath $pointer).Hash
    Check 0 'active=fp32-.*previous=fp32-.*rollbackBinding=stale rollbackValidation=unchecked' -Action Status
    Check 2 'Obsolete catalog' -Action Rollback -Apply
    if ((Get-FileHash -LiteralPath $pointer).Hash -cne $before) {throw 'Pointer changed'}
    Write-Output 'PASS: synthetic revoke, rebuild, stage, activate, stale status and rejected rollback preserved pointer'
} catch {
    [Console]::Error.WriteLine("BLOCKED: $(Get-StorageError $_)")
    exit 2
} finally {
    $env:TEMP=$priorTemp
    $env:TMP=$priorTmp
    $env:DOTNET_CLI_TELEMETRY_OPTOUT=$priorTelemetry
    if ($created) {
        try {Remove-Item -LiteralPath $scratch -Recurse -Force}
        catch {[Console]::Error.WriteLine('BLOCKED: temporary cleanup failed'); exit 2}
    }
}
