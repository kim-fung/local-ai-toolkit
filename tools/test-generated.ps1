#Requires -Version 7.0
# Independent process and external working directory per starter. No user input or live endpoint.
param([switch]$WinUI, [string]$FoundryFeed)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot
$cli=Join-Path $repo 'lait.ps1'
$root=Join-Path ([IO.Path]::GetTempPath()) ('local-ai-toolkit/g-'+[guid]::NewGuid().ToString('N').Substring(0,12))
$null=New-Item -ItemType Directory -Path $root
function Invoke-Checked([string]$File, [string[]]$Tokens) {
    & "$PSHOME/pwsh" -NoProfile -NonInteractive -File $File @Tokens
    if ($LASTEXITCODE) { throw "Starter command failed: $Tokens ($LASTEXITCODE)" }
}
$oldModel,$oldElectron=$env:LAIT_MODEL,$env:LAIT_ELECTRON
try {
    $env:LAIT_MODEL=$env:LAIT_ELECTRON=''
    $cases=@('dotnet search','dotnet vision','electron search')
    if ($WinUI) { $cases+=@('winui knowledge','winui search') }
    if ($FoundryFeed) { $FoundryFeed=(Resolve-Path -LiteralPath $FoundryFeed).Path; $cases+='foundry summarize' }
    foreach ($case in $cases) {
        $framework,$goal=$case.Split(' ')
        $dir=(New-Item -ItemType Directory -Path "$root/$case app").FullName
        Invoke-Checked $cli @('new',$goal,'--framework',$framework,'--destination',$dir,'--apply')
        Invoke-Checked $cli @('validate','--project',$dir)
        $build=@('build','--apply')
        if ($framework -eq 'winui') { $build+=@('--feed',"$repo/examples/winui-local-ai/.local/feed") }
        if ($framework -eq 'foundry') { $build+=@('--feed',$FoundryFeed) }
        Push-Location -LiteralPath $dir
        try {
            Invoke-Checked './lait.ps1' $build
            Invoke-Checked './lait.ps1' @('run','--run-local','--smoke')
            if ($goal -eq 'search' -and $framework -in 'dotnet','electron') {
                # A fresh pwsh process masks a stale LASTEXITCODE from a child script.
                & './test.ps1'
                if ($LASTEXITCODE -ne 0) { throw "Unexpected direct test exit for $case" }
            }
            if ($goal -eq 'search' -and $framework -ne 'dotnet') {
                # Even a regressed console launcher must not reach a live service.
                $env:LAIT_MODEL='fixture:cloud'
                $refusal=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File './run.ps1' -RunLocal
                if ($LASTEXITCODE -ne 2 -or !($refusal -match 'Local inference unavailable for search')) { throw "Expected $framework search refusal" }
                $env:LAIT_MODEL=''
            } elseif ($case -eq 'dotnet vision') {
                $env:LAIT_MODEL='fixture:remote'
                $sample=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File './run.ps1' -RunLocal
                if ($LASTEXITCODE -ne 2 -or !($sample -match 'Sample .*no inference')) { throw 'Live inference failure reported as success' }
                $env:LAIT_MODEL=''
            }
        } finally { Pop-Location }
        foreach ($name in 'LICENSE','NOTICE.md') {
            if ((Get-FileHash -LiteralPath "$dir/$name").Hash -cne (Get-FileHash -LiteralPath "$repo/$name").Hash) { throw "$framework build or smoke did not preserve $name" }
        }
        Invoke-Checked $cli @('validate','--project',$dir)
        if ($case -eq 'dotnet search') {
            $source="$dir/Program.cs"
            $original=[IO.File]::ReadAllText($source)
            $stamp="$dir/bin/Desk.source.sha256"
            $firstRecord=[IO.File]::ReadAllText($stamp)
            [IO.File]::WriteAllText($source,'#error Intentional failed rebuild')
            $null=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$dir/build.ps1" 2>&1
            if (!$LASTEXITCODE -or (Test-Path -LiteralPath $stamp)) { throw 'Failed rebuild retained its record' }
            $edited=$original.Replace('Printing is on level two.', 'Printing is on level three.')
            [IO.File]::WriteAllText($stamp,$firstRecord)
            [IO.File]::WriteAllText($source,$edited)
            $stale=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$dir/run.ps1" -Query 'three' 2>&1
            if (!$LASTEXITCODE -or !($stale -match 'Program.cs changed') -or ($stale -match 'Sample \(no inference\)')) {
                throw 'Edited source must require a rebuild before running'
            }
            Invoke-Checked "$dir/lait.ps1" $build
            $secondRecord=[IO.File]::ReadAllText($stamp)
            [IO.File]::WriteAllText($source,$original)
            [IO.File]::WriteAllText($stamp,$firstRecord)
            $mixed=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$dir/run.ps1" -Query 'three' 2>&1
            if (!$LASTEXITCODE -or !($mixed -match 'DLL differs') -or ($mixed -match 'Sample \(no inference\)')) {
                throw 'Old source and record must not authorize the newer DLL'
            }
            [IO.File]::WriteAllText($source,$edited)
            [IO.File]::WriteAllText($stamp,$secondRecord)
            foreach ($query in 'LEVEL printing','three','two','blue printing') {
                $result=Invoke-Checked "$dir/run.ps1" @('-Query',$query)
                $expected=if ($query -in 'two','blue printing') { 'No match.' } else { '[B] Printing is on level three.' }
                if ($result[-1] -cne "Sample (no inference): $expected") { throw "Edited notice: $query" }
            }
            $validation=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli validate --project $dir 2>&1
            if ($LASTEXITCODE -ne 1 -or !($validation -match 'Starter changed: Program.cs')) { throw 'Expected edited source rejection' }
            'PASS: edited notice, independent rebuild, hit, miss and checkout rejection.'

            # Replace transport in this disposable copy before testing a valid model selection.
            $fixture=$edited -replace '(?s)using var http = .*?if \(ReadReply\(data\)', 'Console.WriteLine("Provider called"); await Task.Yield(); var data = JsonSerializer.Deserialize<JsonElement>("{\"response\":\"Invented basement\"}"); if (ReadReply(data)'
            if (!$fixture.Contains('Provider called') -or $fixture.Contains('http://')) { throw 'Transport was not isolated' }
            [IO.File]::WriteAllText($source,$fixture)
            Invoke-Checked "$dir/build.ps1" @()
            $env:LAIT_MODEL='fixture:1'
            foreach ($query in 'printing','parking') {
                $result=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$dir/run.ps1" -RunLocal -Query $query
                $expected=if ($query -eq 'printing') { '[B] Printing is on level three.' } else { 'No match.' }
                if ($LASTEXITCODE -ne 2 -or $result.Count -ne 3 -or $result[1] -cne 'Local inference unavailable for search. No query sent.' -or
                    $result[-1] -cne "Sample (no inference): $expected") { throw "Search called or trusted provider: $query" }
            }
            foreach ($mode in 'chat','knowledge') {
                $reply=dotnet "$dir/bin/Desk.dll" $mode local
                if ($LASTEXITCODE -or $reply[-1] -cne 'Local model (unverified): Invented basement') { throw "Missing fixture reply: $mode" }
            }
            $env:LAIT_MODEL=''
            'PASS: simulated inference for chat and knowledge only, not search.'
        }
    }
    "PASS: $($cases.Count) independent external builds and smoke checks; no live model."
} finally {
    $env:LAIT_MODEL,$env:LAIT_ELECTRON=$oldModel,$oldElectron
    Remove-Item -LiteralPath $root -Recurse -Force
}
