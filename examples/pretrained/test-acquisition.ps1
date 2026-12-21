#Requires -Version 7.0
$ErrorActionPreference='Stop'
. "$PSScriptRoot/assets.ps1"
. "$PSScriptRoot/preflight.ps1"
function Reject($Action,$Prefix) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message.StartsWith($Prefix)) {return}
        throw
    }
    throw "Expected refusal: $Prefix"
}

$cli="$PSScriptRoot/acquire.ps1"
$unused=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/preview-only-$([guid]::NewGuid())"
# Never supply a real target or valid budget. Check binding rejects unsupported switches
# before even reaching validation and leaves no directory or ledger behind.
foreach ($flag in 'WhatIf','UnexpectedOption') {
    $opts=@{Directory=$unused;Task='Vision';Download=$true;StartAuthorization=$true;Preflight=$true;MaxBytes=1;PriorBytes=0}
    $opts[$flag]=$true
    try { & $cli @opts | Out-Null; throw 'Unexpected argument accepted' }
    catch [System.Management.Automation.ParameterBindingException] {
        if ($_.FullyQualifiedErrorId -notlike 'NamedParameterNotFound*') {throw}
    }
    if(Test-Path -LiteralPath $unused){throw 'Rejected invocation created state'}
}
if ((& $cli -Task All)[0] -notlike 'Manifest only: 127679757*') {throw 'Unexpected preview'}
Reject { & $cli -Download } 'Download requires'
Reject { & $cli -Preflight -Download -MaxBytes 123 } 'Download requires'
Reject { & $cli -StartAuthorization } 'StartAuthorization requires'
Reject { & $cli -Preflight } 'Select a local'

Assert-HostFeatures Retrieval $true X64 X64 $true $false
Reject {Assert-HostFeatures Vision $false X64 X64 $true $true} 'Requires native'
Reject {Assert-HostFeatures Vision $true Arm64 X64 $true $true} 'Requires native'
Reject {Assert-HostFeatures Vision $true X64 X86 $true $true} 'Requires native'
Reject {Assert-HostFeatures Vision $true X64 X64 $false $true} 'Requires SSE2'
foreach ($task in 'Compact','Compare','All') {
    Reject {Assert-HostFeatures $task $true X64 X64 $true $false} 'Compact requires'
    Assert-HostFeatures $task $true X64 X64 $true $true
}
$a=@{Name='a';AvailableFreeSpace=2MB}
$b=@{Name='b';AvailableFreeSpace=65MB}
Assert-FreeSpace $a $b 1MB 1MB
Reject {Assert-FreeSpace $a $b 2MB 1MB} 'Insufficient destination'
Reject {Assert-FreeSpace $a $b 1MB 2MB} 'Insufficient temporary'
Reject {Assert-FreeSpace $b $b 1MB 1MB} 'Insufficient destination'

$trusted=Get-Content -Raw -LiteralPath "$PSScriptRoot/../ort-runtime.ps1"
$files=@(Get-RequiredFiles 'mock' 'tools')
if ($files.Count -ne 7) {throw 'Unexpected prerequisites'}
foreach ($file in $files) {
    $relative=$file.Path.Substring($file.Path.IndexOf('/')+1).Replace('microsoft.windows.ai.machinelearning/2.5.96/','$ml/').Replace('/System.Runtime.dll','').Replace('/coreclr.dll','')
    $pin=$trusted.Split("`n") | Where-Object {$_.Contains($relative) -and $_.Contains([string]$file.Hash)}
    if (!$pin) {throw "Runtime prerequisite drift: $relative"}
}
if (!$trusted.Contains("'microsoft.windows.ai.machinelearning/2.5.96'")) {throw 'Runtime version drift'}
& {
    function Assert-LocalRuntimePath($Path) {if ($Path -notmatch '^(mock|tools)/') {throw 'Unexpected path'}}
    function Test-Path($LiteralPath,$PathType) {$LiteralPath -ne $absent}
    function Get-Item($LiteralPath) {@{Length=10}}
    function Get-FileHash($LiteralPath,$Algorithm) {
        if ($LiteralPath -eq $wrong) {return @{Hash='bad'}}
        $files | Where-Object {$_.Path -eq $LiteralPath}
    }
    $absent=$wrong=''
    if ((Assert-RequiredFiles $files) -ne 30) {throw 'Incorrect DLL space'}
    foreach ($entry in $files) {
        $absent=$entry.Path
        Reject {Assert-RequiredFiles $files} 'Missing prerequisite'
        $absent=''
        if ($entry.Hash) {
            $wrong=$entry.Path
            Reject {Assert-RequiredFiles $files} 'Runtime DLL hash mismatch'
            $wrong=''
        }
    }
}

# Seed a failed transfer; simulate success of file one and failure partway through two.
$plan=@(@{name='first';bytes=30L},@{name='second';bytes=20L})
$log=[IO.MemoryStream]::new()
try {
    Add-AuthorizationLine $log 'v1 80 10'
    $state=Read-Authorization $log $plan
    Assert-Allowance $state 80 10 50
    Reserve-Asset $log $state $plan[0] | Out-Null
    $checkpoint=$log.Length
    Add-AuthorizationLine $log 'first 30 40'
    Reject {Read-Authorization $log $plan} 'Invalid or duplicate'
    $log.SetLength($checkpoint)
    $log.Position=$checkpoint
    Reserve-Asset $log $state $plan[1] | Out-Null
    $retry=Read-Authorization $log $plan
    Reject {Assert-Allowance $retry 80 10 20} 'Authorization mismatch'
    Reject {Assert-Allowance $retry 100 60 20} 'Authorization mismatch'
    Reject {Assert-Allowance $retry 80 60 50} 'Missing assets exceed'
    Assert-Allowance $retry 80 60 20
    Reserve-Asset $log $retry $plan[1] | Out-Null
    $failedAgain=Read-Authorization $log $plan
    Assert-Allowance $failedAgain 80 80 0
    Reject {Reserve-Asset $log $failedAgain $plan[1]} 'Missing assets exceed'
    Add-AuthorizationLine $log 'second 20 80'
    Reject {Read-Authorization $log $plan} 'Invalid or duplicate'
    $log.SetLength($log.Length-1)
    Reject {Read-Authorization $log $plan} 'Invalid authorization ledger'
} finally {$log.Dispose()}
'PASS: preview, explicit opt-ins, synthetic prerequisites, reservations, failed retries and ledger corruption.'
