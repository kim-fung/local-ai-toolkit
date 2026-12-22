# Shared with document-search/Store.cs: 32-byte SHA-256 followed by UTF-8 JSON.
function Assert-Regular([string]$Path,[long]$Max) {
    $item=Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        $item.Length -gt $Max) {throw 'Invalid state file'}
}

function Get-Digest([byte[]]$Bytes) {
    $stream=[IO.MemoryStream]::new($Bytes)
    try {(Get-FileHash -InputStream $stream -Algorithm SHA256).Hash} finally {$stream.Dispose()}
}

function Read-Snapshot($Path) {
    Assert-Regular $Path 4000000
    $bytes=[IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -lt 33) {throw 'Short snapshot'}
    $hash=[BitConverter]::ToString($bytes,0,32).Replace('-','')
    $stream=[IO.MemoryStream]::new($bytes,32,$bytes.Length-32,$false)
    try {
        if ((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -cne $hash) {throw 'Snapshot digest mismatch'}
    } finally {$stream.Dispose()}
    @{Hash=$hash; Text=[Text.Encoding]::UTF8.GetString($bytes,32,$bytes.Length-32)}
}

function Get-Encoder($Export,$Pins) {
    # Preserve Program.cs property order and spelling: Store.Hash hashes serialized bytes.
    [ordered]@{
        lexical='v1/site-sentence/word-set/lexical'; model=$Export
        encoderSource=(Get-FileHash -LiteralPath "$PSScriptRoot/../pretrained/Retrieval.cs" -Algorithm SHA256).Hash
        runtime='1.28.3/CPU/384/mean/L2'
        graph=($Pins | Where-Object name -like '*.onnx').sha256
        vocab=($Pins | Where-Object name -eq 'vocab.txt').sha256
    }
}

function Get-ContractHash($Config) {
    Get-Digest ([Text.Encoding]::UTF8.GetBytes(($Config | ConvertTo-Json -Compress)))
}

function Get-RollbackBinding($Previous,$Epoch) {
    if ($Previous -ceq 'none') {return 'none'}
    if (!$Previous.EndsWith("-$Epoch")) {return 'stale'}
    $export=$Previous.Split('-')[0]
    $task=if ($export -eq 'compact') {'Compact'} else {'Retrieval'}
    $contract=Get-ContractHash (Get-Encoder $export @(Select-Assets $task))
    if ($Previous -cne "$export-$contract-$Epoch") {return 'stale'}
    'current'
}

function Get-Pair($Folder,$Export,$Pins,$Catalog) {
    $index=Read-Snapshot "$Folder/index.bin"
    $config=Get-Encoder $Export $Pins
    $contract=Get-ContractHash $config
    $header='{"Schema":2,"Contract":"'+$contract+'","IndexedCatalog":'+$Catalog.Text+',"Rows":['
    if (!$index.Text.StartsWith($header,[StringComparison]::Ordinal)) {throw 'Incompatible index or obsolete catalog; rebuild with matching export'}
    [ordered]@{schema=1; indexSchema=2; encoder=$config; contract=$contract; catalog=$Catalog.Hash; index=$index.Hash} | ConvertTo-Json -Depth 4 -Compress
}

function Assert-Pack($Folder,$Export,$Pins,$Catalog) {
    $expected=@($Pins.name)+@('pair.json','index.bin')
    $names=@(Get-ChildItem -LiteralPath $Folder -Force -Name)
    if ($names.Count -ne $expected.Count -or @($names | Where-Object {$_ -cnotin $expected}).Count) {throw 'Mixed or incomplete pack'}
    foreach ($pin in $Pins) {Assert-Asset $pin "$Folder/$($pin.name)"}
    Assert-Regular "$Folder/pair.json" 4096
    $pair=Get-Pair $Folder $Export $Pins $Catalog
    if ([IO.File]::ReadAllText("$Folder/pair.json") -cne $pair) {throw 'Paired manifest drift'}
}

# Compile the same reader that serves Search, without the inference assembly or native DLLs.
# The caller holds both leases. Store.Read opens a separate lease only inside scratch.
function Assert-ReadableIndex($Base,$Docs,$Folder,$Contract,$Epoch) {
    if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {throw 'Index validation requires Windows x64 PowerShell 7'}
    function Block($reason) {throw $reason}
    . "$PSScriptRoot/../ort-runtime.ps1"
    $dotnet="$env:ProgramFiles/dotnet"
    $hostExe="$dotnet/dotnet.exe"
    $compiler="$dotnet/sdk/11.0.101/Roslyn/bincore/csc.dll"
    $refs="$dotnet/packs/Microsoft.NETCore.App.Ref/11.0.1/ref/net11.0"
    foreach ($path in $hostExe,$compiler,$refs,"$dotnet/shared/Microsoft.NETCore.App/11.0.1") {
        Assert-LocalRuntimePath $path
        if (!(Test-Path -LiteralPath $path)) {throw 'Index validation requires SDK 11.0.101 and .NET 11.0.1'}
    }
    $work=Resolve-AssetRoot "$Base/pack-check-$([guid]::NewGuid())"
    $prior=$env:DOTNET_CLI_TELEMETRY_OPTOUT
    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        [IO.File]::Copy("$Docs/catalog.bin","$work/catalog.bin")
        [IO.File]::Copy("$Folder/index.bin","$work/index.bin")
        if ((Read-Snapshot "$work/catalog.bin").Hash -cne $Epoch) {throw 'Current catalog changed'}
        $manifest=[IO.File]::ReadAllText("$Folder/pair.json") | ConvertFrom-Json
        if ((Read-Snapshot "$work/index.bin").Hash -cne $manifest.index) {throw 'Copied index drift'}

        $env:DOTNET_CLI_TELEMETRY_OPTOUT='1'
        $src="$PSScriptRoot/../document-search"
        $references=Get-ChildItem -LiteralPath $refs -Filter '*.dll' | ForEach-Object {"-r:$($_.FullName)"}
        $diagnostics=& $hostExe $compiler -nologo -noconfig -nostdlib @references "-out:$work/Validate.dll" `
            "$PSScriptRoot/Validate.cs" "$src/Fixtures.cs" "$src/Search.cs" "$src/Store.cs" 2>&1
        if ($LASTEXITCODE) {throw 'Index validator compilation failed'}
        '{"runtimeOptions":{"tfm":"net11.0","framework":{"name":"Microsoft.NETCore.App","version":"11.0.1"}}}' |
            Set-Content -LiteralPath "$work/Validate.runtimeconfig.json"
        $result=& $hostExe "$work/Validate.dll" $Contract 2>&1
        if ($LASTEXITCODE -or $result -cne 'validated') {throw 'Store.Read rejected catalog, rows or vectors'}
    } finally {
        $env:DOTNET_CLI_TELEMETRY_OPTOUT=$prior
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
