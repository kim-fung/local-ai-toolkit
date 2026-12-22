#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal,[ValidateSet('Small','Medium','Hybrid')][string]$Model='Medium')
$ErrorActionPreference='Stop'
$runner="$PSScriptRoot/run.ps1"
foreach ($id in 'Small','Medium','Hybrid') {
    $output=& $runner -Model $id -Conversation
    if ($LASTEXITCODE -ne 2 -or $output -cnotmatch 'opt-in required') {throw 'Conversation lacked opt-in guard'}
}
$output=& $runner
if ($LASTEXITCODE -ne 2 -or $output -cnotmatch 'opt-in required') {throw 'Default lacked opt-in guard'}
foreach ($bad in @{Model='Other'},@{Question='synthetic'},@{Path='synthetic'}) {
    try { & $runner @bad; throw 'Unexpected input accepted' }
    catch [System.Management.Automation.ParameterBindingException] {}
}
'PASS: knowledge opt-in and closed input guards; no cache inspected.'
if (!$RunLocal) {exit 0}
foreach ($conversation in $false,$true) {
    $options=@('-RunLocal','-Model',$Model)
    if ($conversation) {$options+='-Conversation'}
    $lines=@(& pwsh -NoProfile -NonInteractive -File $runner @options)
    $status=$LASTEXITCODE
    $lines
    if ($status -eq 2) {exit 2}
    if ($status -ne 0 -or $lines -cmatch ' \| FAIL$') {throw 'Local generation checks failed'}
    $expected=if ($conversation) {
        'orphan: ABSTAIN','opening: The garden workshop is in Maple Hall. [garden@1:0-37]',
        'follow-up: The garden workshop starts at noon. [garden@1:38-73]','cancel: CANCELLED',
        'discarded history: ABSTAIN','recovery: The music workshop is in Cedar Hall. [music@1:0-36]',
        'revoked history: ABSTAIN'
    } else {
        'garden: The garden workshop is in Maple Hall. [garden@1:0-37]',
        'music: The music workshop is in Cedar Hall. [music@1:0-36]',
        'unsupported: ABSTAIN','denied: ABSTAIN','stale revision: ABSTAIN','stale index: ABSTAIN',
        'recovery: The music workshop is in Cedar Hall. [music@1:0-36]',
        'late revocation: ABSTAIN','revoked: ABSTAIN'
    }
    $actual=@($lines -cmatch ' \| PASS$' -creplace ' \| PASS$','')
    if (($actual -join "`n") -cne ($expected -join "`n")) {throw 'Unexpected synthetic outcomes'}
    if ($conversation) {
        if ($lines[-1] -cne 'conversation: PASS generations=4' -or
            @($lines -cmatch '^PROVISIONAL \(unverified\): ').Count -lt 7 -or
            $lines -cmatch '^PROVISIONAL .*\[') {throw 'Unexpected provisional output'}
    } elseif ($lines[-1] -cne 'knowledge: PASS generations=5' -or
        $lines -cnotcontains 'Injected invalid candidates rejected=4' -or $lines -cmatch '^PROVISIONAL') {
        throw 'Unexpected knowledge output'
    }
}
exit 0
