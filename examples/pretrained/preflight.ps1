#Requires -Version 7.0
# Helpers only. Loading this file performs no inspection.
function Assert-HostFeatures($Task,$Windows,$OSArchitecture,$ProcessArchitecture,$Sse2,$Avx2) {
    if (!$Windows -or $OSArchitecture -ne 'X64' -or $ProcessArchitecture -ne 'X64') {throw 'Requires native Windows x64 and x64 PowerShell 7'}
    if (!$Sse2) {throw 'Requires SSE2'}
    if ($Task -in 'Compact','Compare','All' -and !$Avx2) {throw 'Compact requires AVX2; review Retrieval separately'}
}

function Get-RequiredFiles($Package,$Dotnet) {
    # Mirror the private locals of Invoke-CachedRuntime. test-acquisition checks for drift.
    $ml = 'microsoft.windows.ai.machinelearning/2.5.96'
    $files = @{
        "$ml/lib/net8.0-windows10.0.17763.0/Microsoft.ML.OnnxRuntime.dll" = '26B652B471807188DA388D773A9915A1629348F84FB7CB30EEFF84AD27360F54'
        "$ml/runtimes/win-x64/native/onnxruntime.dll" = 'F4904F839C48216FA98C83847A9EB8DED25E3258105630CAD98916329A0538EF'
        'system.numerics.tensors/9.0.0/lib/net8.0/System.Numerics.Tensors.dll' = '0E59EB423D5A7D82998A0537653565D05033B07C606D59ED0756C2FF028343DA'
    }
    foreach ($file in $files.Keys) { @{Path="$Package/$file";Hash=$files[$file]} }
    foreach ($tool in 'dotnet.exe','sdk/11.0.101/Roslyn/bincore/csc.dll','packs/Microsoft.NETCore.App.Ref/11.0.1/ref/net11.0/System.Runtime.dll','shared/Microsoft.NETCore.App/11.0.1/coreclr.dll') {
        @{Path="$Dotnet/$tool"}
    }
}

function Assert-RequiredFiles($Files) {
    $bytes=0L
    foreach ($entry in $Files) {
        Assert-LocalRuntimePath $entry.Path
        $name=Split-Path $entry.Path -Leaf
        if (!(Test-Path -LiteralPath $entry.Path -PathType Leaf)) {throw "Missing prerequisite: $name"}
        if ($entry.Hash) {
            if ((Get-FileHash -LiteralPath $entry.Path -Algorithm SHA256).Hash -cne $entry.Hash) {throw "Runtime DLL hash mismatch: $name"}
            $bytes+=(Get-Item -LiteralPath $entry.Path).Length
        }
    }
    $bytes
}

function Assert-FreeSpace($Destination,$Scratch,[long]$Missing,[long]$Copies) {
    $needed=$Missing+1MB
    if ($Destination.Name -eq $Scratch.Name) { $needed+=$Copies+64MB }
    if ($Destination.AvailableFreeSpace -lt $needed) {throw "Insufficient destination space: need $needed bytes"}
    if ($Scratch.AvailableFreeSpace -lt ($Copies+64MB)) {throw "Insufficient temporary space: need $($Copies+64MB) bytes"}
}

function Assert-AcquisitionReady($Task,$Root,$Missing,$Selected) {
    Assert-HostFeatures $Task $IsWindows ([Runtime.InteropServices.RuntimeInformation]::OSArchitecture) `
        ([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture) `
        ([System.Runtime.Intrinsics.X86.Sse2]::IsSupported) ([System.Runtime.Intrinsics.X86.Avx2]::IsSupported)
    function Block($reason) { throw $reason }
    . "$PSScriptRoot/../ort-runtime.ps1"
    $work=Join-Path ([IO.Path]::GetTempPath()) 'local-ai-toolkit'
    Assert-LocalRuntimePath $work
    if (Test-Path -LiteralPath $work -PathType Leaf) {throw 'Expected temporary directory'}
    $dllBytes=Assert-RequiredFiles (Get-RequiredFiles "$env:USERPROFILE/.nuget/packages" "$env:ProgramFiles/dotnet")
    Assert-FreeSpace ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($Root))) `
        ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($work))) $Missing ($Selected+$dllBytes)
    'PASS: architecture, CPU features, disk allowance, three DLL pins and installed tool paths.'
}

# One private directory per grant. Hold the stream exclusively until the last publication.
function Add-AuthorizationLine($Stream,$Line) {
    $data=[Text.Encoding]::ASCII.GetBytes("$Line`n")
    $Stream.Write($data,0,$data.Length)
    if ($Stream -is [IO.FileStream]) { $Stream.Flush($true) } else { $Stream.Flush() }
}

function Read-Authorization($Stream,$Plan) {
    if (!$Stream.Length -or $Stream.Length -gt 1MB) {throw 'Invalid authorization ledger length'}
    $Stream.Position=0
    $reader=[IO.StreamReader]::new($Stream,[Text.Encoding]::ASCII,$false,1024,$true)
    try { $lines=$reader.ReadToEnd().Split("`n") } finally { $reader.Dispose() }
    if ($lines[-1] -ne '' -or $lines[0] -cnotmatch '\Av1 ([1-9][0-9]{0,8}) (0|[1-9][0-9]{0,8})\z') {throw 'Invalid authorization ledger header or interrupted write'}
    $state=@{Limit=[long]$Matches[1];Spent=[long]$Matches[2]}
    if ($state.Limit -gt 250000000 -or $state.Spent -gt $state.Limit) {throw 'Invalid authorization limits'}
    for ($i=1;$i -lt $lines.Length-1;$i++) {
        $record=$lines[$i].Split(' ')
        $asset=@($Plan | Where-Object {$_.name -ceq $record[0]})
        if ($asset.Count -ne 1) {throw 'Unknown reservation'}
        $state.Spent+=$asset[0].bytes
        if ($state.Spent -gt $state.Limit -or $lines[$i] -cne "$($record[0]) $($asset[0].bytes) $($state.Spent)") {throw 'Invalid or duplicate reservation'}
    }
    $state
}

function Assert-Allowance($State,$Limit,$Prior,$Missing) {
    if ($State.Limit -ne $Limit -or $State.Spent -ne $Prior) {throw "Authorization mismatch. Recorded cap $($State.Limit), charged $($State.Spent) bytes; reconcile before retry."}
    if ($Prior+$Missing -gt $Limit) {throw "Missing assets exceed cumulative authorization. Charged $Prior; remaining $($Limit-$Prior) bytes."}
}

function Reserve-Asset($Stream,$State,$Item) {
    Assert-Allowance $State $State.Limit $State.Spent $Item.bytes
    $next=$State.Spent+$Item.bytes
    Add-AuthorizationLine $Stream "$($Item.name) $($Item.bytes) $next"
    $State.Spent=$next
    "Reserved $($Item.bytes) for $($Item.name); charged $next, remaining $($State.Limit-$next) bytes."
}
