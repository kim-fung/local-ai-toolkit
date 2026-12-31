#Requires -Version 7.2
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
$runner="$PSScriptRoot/run.ps1"
function Check($condition,$name) { if (!$condition) {throw "Failed: $name"} }
foreach ($flags in @(@{},@{Demo=$true},@{RunLocal=$true;Manual=$true})) {
    $result=& $runner @flags
    Check ($LASTEXITCODE -eq 2 -and $result -like 'Blocked: choose*') 'opt-in'
}
$prior=$env:USERPROFILE
$x64=$IsWindows -and [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'X64'
$root=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/notes-test-$([guid]::NewGuid())"
try {
    if ($x64) {
        $env:USERPROFILE=$root
        $result=& $runner -RunLocal -Demo
        Check ($LASTEXITCODE -eq 2 -and $result -like 'Blocked: missing cached model*') 'missing cache'
        $pin=(Import-PowerShellDataFile "$PSScriptRoot/../cached-qwen/pins.psd1").Medium
        $fake=New-Item -ItemType Directory "$root/.foundry/cache/models/Microsoft/$($pin.Folder)"
        'synthetic' | Set-Content -LiteralPath "$fake/genai_config.json"
        $result=& $runner -RunLocal -Demo
        Check ($LASTEXITCODE -eq 2 -and $result -like 'Blocked: unverified model*') 'modified cache'
    }
} finally {
    $env:USERPROFILE=$prior
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
$lines=@(('x'*241),'Choose oak.','','Choose oak.','Who pays?','','A9 d','A1 d','B2 q','compare','quit')
$text=($lines | pwsh -NoProfile -File $runner -Manual) -join "`n"
Check ($LASTEXITCODE -eq 0 -and $text.Contains('No answer') -and $text.Contains('Not added') -and $text.Contains('No change')) 'manual guards'
Check ($text.Contains("Decisions`n  [A1] Choose oak.") -and $text.Contains("Unresolved questions`n  [B2] Who pays?") -and $text.Contains('(= B1)')) 'manual review'
"PASS: mode guards, $(if ($x64) {'cache guards, '})manual review and comparison$(if (!$x64) {'. Skipped: cache guards, which need Windows x64'})"
Add-Type -LiteralPath "$PSScriptRoot/Notes.cs"
$commands=[PrivateNotes+Commands]::new()
$keys=[Collections.Generic.Queue[ConsoleKeyInfo]]::new()
$next=[Func[Nullable[ConsoleKeyInfo]]]{if ($keys.Count) { $keys.Dequeue() }}
function Queue-Keys([string]$text) {
    foreach ($c in $text.ToCharArray()) {
        $key=switch ([int]$c) {
            13 { 'Enter' }
            27 { 'Escape' }
            8 { 'Backspace' }
            default { [string]$c }
        }
        $keys.Enqueue([ConsoleKeyInfo]::new($c,[ConsoleKey]$key,$false,$false,$false))
    }
}
Queue-Keys "draft`rqu"
$commands.Poll($next)
Queue-Keys "ix`bt`r`e"
$stopped=$false
try { $commands.Poll($next) } catch [OperationCanceledException] { $stopped=$true }
Check $stopped 'Escape cancels generation'
Check ($commands.Read({throw 'unexpected read'}) -ceq 'draft') 'first queued command'
Check ($commands.Read({throw 'unexpected read'}) -ceq 'quit') 'quit survives polling and cancellation'
Queue-Keys 'qu'
$commands.Poll($next)
Check ($commands.Read({'it'}) -ceq 'quit') 'command split across generation and review'
Check ($commands.Read({'draft'}) -ceq 'draft') 'prefix consumed only once'
"`nPASS: synthetic type-ahead and cancellation"
if ($RunLocal) {
    $result=& $runner -RunLocal -Demo
    Check ($LASTEXITCODE -eq 0) 'runtime'
    foreach ($label in '[A1] Decisions','[A2] Unresolved questions','[B1] Decisions','[B2] Other') {
        Check ($result.Trim() -ccontains $label) $label
    }
    $result
    'PASS: local synthetic draft'
}
