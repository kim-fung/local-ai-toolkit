#Requires -Version 7.4
# Accept only a named, explicit directory. Do not echo unexpected arguments.
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or $args.Count -ne 2 -or $args[0] -isnot [string] -or $args[0] -ne '-Directory' -or $args[1] -isnot [string]) {
    'BLOCKED: On Windows specify -Directory with one absolute local folder.'
    exit 2
}

function Assert-LocalDirectory([string]$Path) {
    if ($Path -notmatch '\A[A-Za-z]:\\[^\\]' -or $Path.Substring(3) -match '[:*?"<>|~\x00-\x1f]|[. ](\\|$)|\\\\') { throw 'Invalid folder' }
    $at = $Path.Substring(0,3)
    if ([IO.DriveInfo]::new($at).DriveType -ne 'Fixed') { throw 'Expected fixed drive' }
    foreach ($part in $Path.Substring(3).Split('\')) {
        $at = [IO.Path]::Combine($at,$part)
        $flags = [IO.File]::GetAttributes($at)
        # Reparse points, offline files, recall on open or on data access.
        if (([int]$flags -band 0x441400) -or !($flags -band [IO.FileAttributes]::Directory)) { throw 'Unsafe folder' }
    }
}

function Get-LocalFile([string]$Path) {
    if ([int][IO.File]::GetAttributes($Path) -band 0x441410) { throw 'Unsafe file' }
    $file = Get-Item -Force -LiteralPath $Path
    if ($file.LinkType) { throw 'Linked file' }
    $file
}

try {
    $directory = $args[1].Replace('/','\').TrimEnd('\')
    Assert-LocalDirectory $directory
    Assert-LocalDirectory $PSScriptRoot
    $manifest = Get-LocalFile "$PSScriptRoot\feed.csv"
    $plan = @(Import-Csv -LiteralPath $manifest.FullName -WarningAction Stop)
    $seen = @{}
    if ($plan.Count -ne 8) { throw 'Unexpected plan' }
    foreach ($item in $plan) {
        if ($item.archive -cnotmatch '\Amicrosoft\.(?:[a-z0-9]+\.)+\d+\.\d+\.\d+(?:\.\d+)?\.nupkg\z' -or
            $seen.ContainsKey($item.archive) -or $item.bytes -notmatch '\A[1-9][0-9]{0,8}\z' -or
            $item.sha256 -cnotmatch '\A[A-F0-9]{64}\z') { throw 'Invalid plan' }
        $seen[$item.archive] = $true
    }
} catch {
    'BLOCKED: Check the absolute fixed-drive folder and trusted feed.csv. No links or offline storage.'
    exit 2
}

$matched = 0
foreach ($item in $plan) {
    try {
        $file = Get-LocalFile ([IO.Path]::Combine($directory,$item.archive))
        if ($file.Length -ne [long]$item.bytes) { $status = 'Wrong size' }
        elseif ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -cne $item.sha256) { $status = 'Wrong SHA-256' }
        else { $status = 'OK'; $matched++ }
    } catch [IO.FileNotFoundException] { $status = 'Missing' }
    catch { $status = 'Unsafe or unreadable' }
    '{0}: {1}' -f $status,$item.archive
}
"$matched/8 archives match feed.csv. Signatures and extra entries not checked."
if ($matched -ne 8) { exit 1 }
exit 0
