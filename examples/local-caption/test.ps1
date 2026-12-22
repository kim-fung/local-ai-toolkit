#Requires -Version 7.0
[CmdletBinding()]param([switch]$RunLocal)
. "$PSScriptRoot/assets.ps1"
function ExpectBlock([scriptblock]$action,[string]$reason) {
    try { & $action } catch {
        if ($_.Exception.Message.StartsWith("Caption blocked: $reason")) { return }
        throw
    }
    throw "Missing guard: $reason"
}
ExpectBlock { & "$PSScriptRoot/acquire.ps1" } 'review README'
if (($files.Values | ForEach-Object { $_[0] } | Measure-Object -Sum).Sum -ne 244535005) { throw 'budget drift' }
Assert-LocalRuntimePath $root
[void][IO.Directory]::CreateDirectory($root)
$fake="$root/$([guid]::NewGuid()).test"
try {
    [IO.File]::WriteAllBytes($fake,[byte[]]::new(184))
    ExpectBlock { CheckFile $fake $files['generation_config.json'] } 'digest mismatch'
    ExpectBlock { CheckFile $fake $files['config.json'] } 'unexpected file type or size'
} finally { [IO.File]::Delete($fake) }
Write-Host 'PASS: consent, budget, size and digest guards'
$options=@(if ($RunLocal) { '-Real' })
& pwsh -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" @options
exit $LASTEXITCODE
