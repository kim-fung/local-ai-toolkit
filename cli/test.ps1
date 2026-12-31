#Requires -Version 7.0
param([ValidateSet('net10.0','net11.0')][string]$Framework = $(if ((dotnet --version) -like '10.*') { 'net10.0' } else { 'net11.0' }))
$ErrorActionPreference = 'Stop'
$bin = "$PSScriptRoot/bin/Release/$Framework"
$exe = "$bin/lait.exe"
$scriptPath = "$PSScriptRoot/../lait.ps1"
$pwsh = "$env:ProgramFiles/PowerShell/7/pwsh.exe"
$work = Join-Path "$PSScriptRoot/obj" "comparison $([guid]::NewGuid())"

function Invoke-Child([string]$File, [string[]]$Tokens) {
    $start = [Diagnostics.ProcessStartInfo]::new($File)
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $work
    $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $start.RedirectStandardInput = $true
    foreach ($token in $Tokens) { $start.ArgumentList.Add($token) }
    $process = [Diagnostics.Process]::Start($start)
    try {
        $process.StandardInput.Close()
        $out = $process.StandardOutput.ReadToEndAsync()
        $err = $process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(30000)) { $process.Kill($true); throw 'CLI timeout' }
        [pscustomobject]@{ Code=$process.ExitCode; Out=$out.Result; Err=$err.Result }
    } finally { $process.Dispose() }
}

function Compare-Command([string[]]$Tokens, [int]$Code, [bool]$Creates = $false) {
    $report = Join-Path $work 'review & details.json'
    $expected = Invoke-Child $pwsh (@('-NoProfile','-File',$scriptPath) + $Tokens)
    if ((Test-Path -LiteralPath $report) -ne $Creates) { throw 'Unexpected script write behavior' }
    if ($Creates) {
        $content = Get-Content -LiteralPath $report -Raw
        Remove-Item -LiteralPath $report
    }
    if ($Tokens[0] -ceq '--version' -and $expected.Out.TrimEnd("`r","`n") -cne 'lait 1.0.0-beta.6') {
        throw "Unexpected version: $expected"
    }
    $actual = Invoke-Child $exe $Tokens
    if ($expected.Code -ne $Code -or $actual.Code -ne $Code -or
        $expected.Out -cne $actual.Out -or $expected.Err -cne $actual.Err -or
        (Test-Path -LiteralPath $report) -ne $Creates) {
        throw "Mismatch: $Tokens; script=$expected; lait.exe=$actual"
    }
    if ($Creates) {
        if ((Get-Content -LiteralPath $report -Raw) -cne $content) { throw 'lait.exe report mismatch' }
        Remove-Item -LiteralPath $report
    }
    "PASS $Code : $Tokens"
}

function Test-Launcher {
    $completion = Invoke-Child $exe @('completion','powershell')
    if ($completion.Code -or $completion.Err -or $completion.Out -cnotmatch '^Register-ArgumentCompleter -Native -CommandName lait,lait\.exe -ScriptBlock') {
        throw 'Expected PowerShell completion source only'
    }
    $null = [scriptblock]::Create($completion.Out)
    'PASS lait.exe completion source parses without registration'

    $fixture = "$work/fixture"
    $copy = "$fixture/cli/bin/Release/$Framework"
    $null = New-Item -ItemType Directory -Path $copy -Force
    Copy-Item "$bin/lait.*" -Destination $copy
    Set-Content -LiteralPath "$fixture/local-ai-toolkit.ps1" -Value 'exit 93'
    $missing = Invoke-Child "$copy/lait.exe" @('help')
    if ($missing.Code -ne 1 -or $missing.Err -cnotmatch '^lait: expected lait\.ps1') { throw 'Missing checkout not rejected' }
    'PASS lait.exe missing canonical script fails closed'
    Set-Content -LiteralPath "$fixture/lait.ps1" -Value 'ConvertTo-Json -InputObject $args -Compress; exit 37'
    $literal = @('two words','a"b','end slash \','','$(exit 92); & |','--run-local','-Apply','--inspect-project')
    $probe = Invoke-Child "$copy/lait.exe" $literal
    if ($probe.Code -ne 37 -or $probe.Err -or $probe.Out.Trim() -cne (ConvertTo-Json -InputObject $literal -Compress)) {
        throw "Literal argument/exit failure: $probe"
    }
    'PASS lait.exe literal argv and exit 37'
}

$null = New-Item -ItemType Directory -Path $work
try {
    Set-Content -LiteralPath "$work/lait.ps1" -Value 'exit 91'
    Set-Content -LiteralPath "$work/pwsh.exe" -Value 'not executable'
    Test-Launcher
    $scriptPath = (Resolve-Path $scriptPath).Path
    Compare-Command @() 0
    Compare-Command @('--version') 0
    Compare-Command @('models','--help') 0
    Compare-Command @('setup') 0
    Compare-Command @('notacommand') 2
    Compare-Command @('run','--run-local') 2
    Compare-Command @('export','--destination','') 2
    Compare-Command @('export','--destination','missing/report.json','--apply') 1
    $preview = @('export','--destination','review & details.json')
    Compare-Command $preview 0
    Compare-Command ($preview + '-App') 2
    Compare-Command ($preview + '--apply=true') 2
    Compare-Command ($preview + '--apply' + '-Apply') 2
    Compare-Command ($preview + '--apply') 0 $true
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
