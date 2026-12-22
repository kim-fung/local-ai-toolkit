#requires -Version 7.2
# Static inspection only. No SDK assembly load, restore, model lookup or launch path.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Digest([string]$text) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}

function CheckedItem([string]$path, [bool]$directory) {
    $item = Get-Item -LiteralPath $path -Force
    if ($item.PSIsContainer -ne $directory -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Unexpected file type'
    }
    $item.FullName
}

$result = [ordered]@{
    status = 'blocked'; stage = 'arguments'; managerStarted = $false; inferenceRun = $false
    verifiedPackages = 0; verifiedBytes = 0
}
try {
    if ($args.Count) { throw 'No overrides supported' }
    $result.stage = 'lock'
    $lock = [IO.File]::ReadAllText((CheckedItem "$PSScriptRoot/packages.lock.json" $false)).Replace("`r`n", "`n")
    if ((Digest $lock) -cne '443A5736EB23F3A984F87CDCCD39CAD520D5422C72416C28ED2B7F2ABCB77E34') {
        throw 'Lock changed'
    }
    [string[]]$names = ($lock | ConvertFrom-Json -AsHashtable).dependencies.Values |
        ForEach-Object { $_.GetEnumerator() } |
        ForEach-Object { "$($_.Key).$($_.Value.resolved).nupkg".ToLowerInvariant() } | Sort-Object -Unique
    [array]::Sort($names, [StringComparer]::Ordinal)

    $result.stage = 'feed'
    $deps = CheckedItem "$PSScriptRoot/.local-deps" $true
    $feed = CheckedItem "$deps/feed" $true
    $bytes = 0L
    $manifest = foreach ($name in $names) {
        $path = CheckedItem "$feed/$name" $false
        $bytes += [IO.FileInfo]::new($path).Length
        "$name $((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash)"
    }
    if ((Digest ($manifest -join "`n")) -cne '5A7E36B87181B9DC702D1F9B3B1071BFCF87C0DBEC8DEB18653EC0F0ECE8F188') {
        throw 'Feed changed'
    }
    $result.verifiedPackages = $names.Count
    $result.verifiedBytes = $bytes

    $result.stage = 'sdk-contract'
    $archive = [IO.Compression.ZipFile]::OpenRead("$feed/microsoft.ai.foundry.local.2.5.0.nupkg")
    try {
        $reader = [IO.StreamReader]::new($archive.GetEntry('lib/net9.0/Microsoft.AI.Foundry.Local.xml').Open())
        try { [xml]$api = $reader.ReadToEnd() } finally { $reader.Dispose() }
    } finally { $archive.Dispose() }
    $prefix = 'P:Microsoft.AI.Foundry.Local.Configuration'
    $telemetry = $api.SelectSingleNode("//member[@name='$prefix.DisableNonessentialTelemetry']").InnerText
    $catalog = $api.SelectSingleNode("//member[@name='$prefix.CatalogUrls']").InnerText
    if ($telemetry -notmatch 'may still send a minimal ProcessInfo event' -or
        $catalog -notmatch 'Defaults to the Azure Foundry Local Catalog if empty') {
        throw 'Contract requires review'
    }
    $result.stage = 'isolation'
    $result.blockers = @('process-info-possible', 'empty-catalog-defaults-to-azure',
        'no-verified-egress-boundary', 'no-disposable-profile', 'model-not-qualified')
} catch {
    $result | ConvertTo-Json -Compress
    exit 2
}
$result | ConvertTo-Json -Compress
exit 3
