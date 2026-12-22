#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { 'WinUI feed tests require Windows.'; exit 0 }
$root = [IO.Path]::Combine([IO.Path]::GetTempPath(),"private-feed-$([guid]::NewGuid())")
function Assert-Check([int]$Code, [string[]]$Arguments, [string[]]$Expected, [string]$Checker = "$PSScriptRoot/check-feed.ps1") {
    $lines = @(& $Checker @Arguments *>&1)
    if ($LASTEXITCODE -ne $Code -or $lines -match 'private-feed-|[A-Za-z]:[\\/]|\\\\') { throw 'Unexpected exit or private output' }
    foreach ($line in $Expected) {
        if ($lines -cnotcontains $line) { throw 'Unexpected archive result' }
    }
}

Assert-Check 2 @() @()
Assert-Check 2 @($root) @()
Assert-Check 2 @('-Directory',$root) @()
Assert-Check 2 @('-Directory','\\invalid\share') @()
if ([IO.Directory]::Exists($root)) { throw 'Preflight created a folder' }
$null = [IO.Directory]::CreateDirectory($root)
try {
    $plan = @(Import-Csv -LiteralPath "$PSScriptRoot/feed.csv")
    $missing = @($plan | ForEach-Object { "Missing: $($_.archive)" })
    $options = @('-Directory',$root)
    Assert-Check 2 @('-Directory',"$root\..") @()
    Assert-Check 2 @('-Directory',$root,'-Other') @()
    Assert-Check 1 $options $missing
    if ((Get-ChildItem -Force -LiteralPath $root)) { throw 'Empty fixture changed' }

    $small = $plan | Sort-Object { [long]$_.bytes } | Select-Object -First 1
    $path = [IO.Path]::Combine($root,$small.archive)
    [IO.File]::WriteAllBytes($path,[byte[]]@(42))
    Assert-Check 1 $options @("Wrong size: $($small.archive)",$missing[-1])
    [IO.File]::WriteAllBytes($path,[byte[]]::new([int]$small.bytes))
    $before = (Get-FileHash -LiteralPath $path).Hash
    Assert-Check 1 $options @("Wrong SHA-256: $($small.archive)",$missing[-1])
    if ((Get-FileHash -LiteralPath $path).Hash -ne $before) { throw 'Fixture modified' }
    $link = [IO.Path]::Combine($root,$plan[0].archive)
    $null = New-Item -ItemType HardLink -Path $link -Target $path
    Assert-Check 1 $options @("Unsafe or unreadable: $($plan[0].archive)","Unsafe or unreadable: $($small.archive)")
    $target = [IO.Directory]::CreateDirectory("$root\target")
    $null = New-Item -ItemType Junction -Path "$root\alias" -Target $target.FullName
    Assert-Check 2 @('-Directory',"$root\alias") @()

    # Exercise success and same-size corruption without relying on a private feed.
    $copy = "$root\check-feed.ps1"
    Copy-Item -LiteralPath "$PSScriptRoot/check-feed.ps1" -Destination $copy
    $feed = [IO.Directory]::CreateDirectory("$root\feed").FullName
    $fixture = foreach ($i in 1..8) {
        $name = "microsoft.fixture$i.1.0.0.nupkg"
        $bytes = [byte[]]@(42,$i)
        [IO.File]::WriteAllBytes("$feed\$name",$bytes)
        [pscustomobject]@{
            archive = $name
            bytes = $bytes.Length
            sha256 = (Get-FileHash -LiteralPath "$feed\$name" -Algorithm SHA256).Hash
            terms = 'synthetic'
        }
    }
    $fixture | Export-Csv -LiteralPath "$root\feed.csv" -NoTypeInformation
    $summary = 'archives match feed.csv. Signatures and extra entries not checked.'
    Assert-Check 0 @('-Directory',$feed) @("8/8 $summary") $copy
    $changed = $fixture[3].archive
    [IO.File]::WriteAllBytes("$feed\$changed",[byte[]]@(43,4))
    Assert-Check 1 @('-Directory',$feed) @("Wrong SHA-256: $changed","7/8 $summary") $copy
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
'WinUI offline feed fixtures passed.'
