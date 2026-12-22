#Requires -Version 7.4
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
$stage=Join-Path $PSScriptRoot 'stage.ps1'
$pwsh=Join-Path $PSHOME $(if ($IsWindows) {'pwsh.exe'} else {'pwsh'})
function Publish([string[]]$Rows, [string]$Route) {
    $expected=@('first','metrics')
    if ($Route -ne 'Return') {$expected+=@('warm1','warm2','warm3','pair1','pair2','wall','cancel','recovery')}
    foreach ($line in $Rows) {
        if ($line -cmatch '^(?:first|warm[123]|pair[12]|recovery) [0-9]+(?: [0-9]+\.[0-9]{2}){3}$|^metrics(?: [0-9]+\.[0-9]+){4} -?[0-9]+\.[0-9]{2}$|^(?:wall|cancel) [0-9]+\.[0-9]{2,3}$') {
            $key=$line.Split(' ')[0]
            if ($key -cnotin $expected) {throw 'Duplicate or unexpected metric'}
            $expected=@($expected | Where-Object {$_ -cne $key})
            $line
        } elseif ($line -cmatch '^(blocked|failed (runtime|load|first|warm|pair|cancel|recovery|metrics))$') {
            $line
            throw 'Incomplete'
        } else {throw 'Unexpected output suppressed'}
    }
    if ($expected.Count) {throw 'Missing metric'}
}
if (!$RunLocal) {
    $guard=& $pwsh -NoProfile -NonInteractive -File $stage -Route Small 2>$null
    if ($LASTEXITCODE -ne 2 -or "$guard" -cne 'blocked') {throw 'Opt-in guard failed'}
    foreach ($bad in @('first private','metrics 1','unrecognized')) {
        $visible=@()
        try {Publish @($bad) Return | ForEach-Object {$visible+=$_}} catch {
            if (!$visible.Count -and $_.Exception.Message -eq 'Unexpected output suppressed') {continue}
        }
        throw 'Redaction guard failed'
    }
    'PASS guards only; no model access'
    exit 0
}
$budget=[Diagnostics.Stopwatch]::StartNew()
$failed=$false
foreach ($route in 'Small','Medium','Return') {
    if ($budget.Elapsed.TotalSeconds -ge 120) {"$route skipped: budget"; $failed=$true; continue}
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $rows=@(& $pwsh -NoProfile -NonInteractive -File $stage -Route $route -RunLocal 2>$null)
    $code=$LASTEXITCODE
    $timer.Stop()
    "$route routeMs=$($timer.ElapsedMilliseconds) exit=$code"
    try {Publish $rows $route} catch {'Incomplete or invalid report'; $failed=$true}
    if ($code) {$failed=$true}
}
exit [int]$failed
