#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param(
    [switch]$Preview,
    [ValidateSet('Status','Stage','Validate','Activate','Rollback','Search')][string]$Action='Status',
    [ValidateSet('FP32','Compact')][string]$Model,
    [ValidatePattern('\A[a-zA-Z0-9-]{1,40}\z')][string]$Store='demo',
    [switch]$Apply,
    [switch]$RunLocal,
    [ValidateRange(1,72)][int]$Probe=1,
    [switch]$SimulateFailure
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../document-search/storage.ps1"

$writer=$null
$reader=$null
$pending=$null
try {
    if ($Preview) {
        if ($Apply -or $RunLocal) {throw 'omit -Apply and -RunLocal for preview'}
        Get-ModelHint $Model
        'Stage needs a matching working index and -Apply. Search reads the active pair with -RunLocal.'
        return
    }
    $mutate=$Action -in 'Stage','Activate','Rollback'
    if ($mutate -ne $Apply.IsPresent) {throw "Stage, Activate and Rollback require -Apply; omit it for read-only actions. $(Get-ModelHint $Model)"}
    if (($Action -eq 'Search') -ne $RunLocal.IsPresent) {throw 'Search requires -RunLocal; omit it for other actions'}
    if ($Action -ne 'Search' -and $PSBoundParameters.ContainsKey('Probe')) {throw '-Probe is for Search only'}
    if (($Action -in 'Stage','Validate','Activate') -ne [bool]$Model) {throw 'Specify -Model only for Stage, Validate or Activate'}
    if ($SimulateFailure -and $Action -notin 'Activate','Rollback') {throw 'Failure control requires a switch operation'}
    . "$PSScriptRoot/../pretrained/assets.ps1"
    . "$PSScriptRoot/pack.ps1"
    $base=Get-DocumentBase
    $root=Resolve-AssetRoot "$base/packs-$Store"
    $docs=Resolve-AssetRoot "$base/documents-$Store"
    if (![IO.Directory]::Exists($root)) {
        if ($Action -eq 'Status') {Write-Output 'active=none staged=none rollbackBinding=none'; return}
        if ($Action -ne 'Stage') {throw 'Stage a pair first'}
    }

    # Hold the document writer's own lease while comparing and publishing.
    Assert-Regular "$docs/lease" 0
    $reader=[IO.File]::Open("$docs/lease",'Open','Read','None')
    $catalog=Read-Snapshot "$docs/catalog.bin"
    $epoch=$catalog.Hash
    if ($Action -eq 'Stage') {
        [void][IO.Directory]::CreateDirectory($root)
        if (![IO.File]::Exists("$root/lease")) {
            [IO.File]::Open("$root/lease",'CreateNew','Write','None').Dispose()
        }
    }
    Assert-Regular "$root/lease" 0
    $writer=[IO.File]::Open("$root/lease",'Open','Read','None')
    $revision='(fp32|compact)-[0-9A-F]{64}-[0-9A-F]{64}'
    $folders=@()
    $active='none'
    $previous='none'
    foreach ($entry in Get-ChildItem -Force -LiteralPath $root) {
        if ($entry.Name -ceq 'lease') {continue}
        if ($entry.Name -ceq 'current') {
            Assert-Regular $entry.FullName 512
            $state=[IO.File]::ReadAllText($entry.FullName)
            if ($state -cnotmatch "\A(?<body>v1 (?<now>$revision) (?<old>$revision|none)) (?<digest>[0-9A-F]{64})\z") {throw 'Invalid pointer'}
            if ((Get-Digest ([Text.Encoding]::UTF8.GetBytes($Matches.body))) -cne $Matches.digest) {throw 'Pointer drift'}
            $active=$Matches.now
            $previous=$Matches.old
        } elseif ($entry.PSIsContainer -and $entry.Name -cmatch "\A$revision\z") {
            [void](Resolve-AssetRoot $entry.FullName)
            $folders+=$entry.Name
        } else {throw 'Unexpected lifecycle entry; inspect isolated store'}
    }
    if ($active -ne 'none' -and ($active -cnotin $folders -or $previous -ceq $active -or
        ($previous -ne 'none' -and $previous -cnotin $folders))) {throw 'Broken pointer'}

    $target=if ($Action -eq 'Rollback') {$previous} else {$active}
    if (!$Model -and $target -eq 'none') {
        if ($Action -eq 'Search') {throw 'No active pair'}
        if ($Action -eq 'Rollback') {throw 'No previous pair'}
        Write-Output "active=none staged=$($folders -join ',') rollbackBinding=none"
        return
    }
    $export=if ($Model) {$Model.ToLowerInvariant()} else {$target.Split('-')[0]}
    $task=if ($export -eq 'compact') {'Compact'} else {'Retrieval'}
    $pins=@(Select-Assets $task)
    $contract=Get-ContractHash (Get-Encoder $export $pins)
    if ($Model) {$target="$export-$contract-$epoch"}
    if (!$target.EndsWith("-$epoch")) {throw 'Obsolete catalog or revocation state; rebuild and stage a current pair'}
    if ($target -cne "$export-$contract-$epoch") {throw 'Obsolete encoder contract; rebuild and stage a current pair'}
    $folder="$root/$target"
    if ($Action -eq 'Stage') {
        $assets=Resolve-AssetRoot "$base/models"
        if ($target -cin $folders) {throw 'Immutable revision already staged; use Validate'}
        foreach ($pin in $pins) {Assert-Asset $pin "$assets/$($pin.name)"}
        Assert-Regular "$docs/index.bin" 4000000
        $pending="$root/incoming-$([guid]::NewGuid())"
        [void][IO.Directory]::CreateDirectory($pending)
        foreach ($pin in $pins) {[IO.File]::Copy("$assets/$($pin.name)","$pending/$($pin.name)")}
        [IO.File]::Copy("$docs/index.bin","$pending/index.bin")
        $pair=Get-Pair $pending $export $pins $catalog
        [IO.File]::WriteAllText("$pending/pair.json",$pair)
        Assert-ReadableIndex $base $docs $pending $contract $epoch
        # Windows can briefly deny a directory rename just after a large graph copy.
        # Recheck the entire candidate before each bounded retry under the same leases.
        for ($attempt=1; ; $attempt++) {
            Assert-Pack $pending $export $pins $catalog
            try {
                [IO.Directory]::Move($pending,$folder)
                break
            } catch [IO.IOException],[UnauthorizedAccessException] {
                # Directory.Move can report ERROR_ACCESS_DENIED as IOException (0x80070005).
                if (!$IsWindows -or $_.Exception.GetBaseException().HResult -ne -2147024891 -or
                    $attempt -ge 3 -or (Test-Path -LiteralPath $folder)) {throw}
            }
        }
        $pending=$null
        Write-Output "staged=$target active=$active"
        return
    }
    if ($target -cnotin $folders) {throw 'No staged pair for current catalog; rebuild and stage'}
    Assert-Pack $folder $export $pins $catalog
    if ($Action -eq 'Status') {
        $binding=Get-RollbackBinding $previous $epoch
        Write-Output "integrity=checked active=$active previous=$previous rollbackBinding=$binding rollbackValidation=unchecked staged=$($folders -join ',')"
        return
    }
    if ($Action -eq 'Search') {
        if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {throw 'Search requires Windows x64 PowerShell 7'}
        if ($export -eq 'compact' -and ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {throw 'Compact requires AVX2'}
        function Block($reason) {throw $reason}
        . "$PSScriptRoot/../ort-runtime.ps1"

        # Keep both original leases through scoring. Store opens its own lease in scratch.
        $work=Resolve-AssetRoot "$base/pack-search-$([guid]::NewGuid())"
        Assert-LocalRuntimePath $work
        New-Item -ItemType Directory -Path $work | Out-Null
        $pending=$work
        foreach ($file in @($pins.name)+@('pair.json','index.bin')) {
            [IO.File]::Copy("$folder/$file","$work/$file")
        }
        Assert-Pack $work $export $pins $catalog
        [IO.File]::Copy("$docs/catalog.bin","$work/catalog.bin")
        if ((Read-Snapshot "$work/catalog.bin").Hash -cne $epoch) {throw 'Current catalog changed'}

        $src="$PSScriptRoot/../document-search"
        $encoder="$PSScriptRoot/../pretrained/Retrieval.cs"
        $hash=(Get-FileHash -LiteralPath $encoder -Algorithm SHA256).Hash
        $sources=@("$src/Program.cs","$src/Fixtures.cs","$src/Search.cs","$src/Store.cs","$src/Tests.cs",$encoder)
        Invoke-CachedRuntime -Work $work -Sources $sources -AppArgs 'search',$export,$work,'-','hybrid',$Probe,$hash
        return
    }
    Assert-ReadableIndex $base $docs $folder $contract $epoch
    if ($Action -eq 'Validate') {
        Write-Output "validated=$target active=$active previous=$previous staged=$($folders -join ',')"
        return
    }
    if ($active -ceq $target) {throw 'Pair already active'}
    if ($export -eq 'compact' -and ![System.Runtime.Intrinsics.X86.Avx2]::IsSupported) {throw 'Compact requires AVX2'}
    # One same-directory publication point for both the active and fallback IDs.
    $pending="$root/switch-$([guid]::NewGuid())"
    $body="v1 $target $active"
    $digest=Get-Digest ([Text.Encoding]::UTF8.GetBytes($body))
    [IO.File]::WriteAllText($pending,"$body $digest")
    if ($SimulateFailure) {throw 'Synthetic pre-publication failure; pointer unchanged'}
    [IO.File]::Move($pending,"$root/current",$true)
    $pending=$null
    Write-Output "active=$target previous=$active"
} catch {
    [Console]::Error.WriteLine("BLOCKED: $(Get-StorageError $_)")
    exit 2
} finally {
    try {
        if ($pending -and (Test-Path -LiteralPath $pending)) {Remove-Item -LiteralPath $pending -Recurse -Force}
    } catch {
        [Console]::Error.WriteLine('BLOCKED: temporary cleanup failed')
        exit 2
    } finally {
        if ($writer) {$writer.Dispose()}
        if ($reader) {$reader.Dispose()}
    }
}
