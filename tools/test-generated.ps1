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
            [IO.File]::WriteAllText($source,'#error Intentional failed rebuild')
            $broken=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$dir/run.ps1" -Query 'three' 2>&1
            if (!$LASTEXITCODE -or !("$broken" -match 'Intentional failed rebuild') -or ("$broken" -match 'Sample \(no inference\)')) { throw 'A failed build must stop the run and say why' }
            $edited=$original.Replace('Printing is on level two.', 'Printing is on level three.')
            [IO.File]::WriteAllText($source,$edited)
            foreach ($query in 'LEVEL printing','three','two','blue printing') {
                $result=Invoke-Checked "$dir/run.ps1" @('-Query',$query)
                $expected=if ($query -in 'two','blue printing') { 'No match.' } else { '[B] Printing is on level three.' }
                if ($result[-1] -cne "Sample (no inference): $expected") { throw "Edited notice: $query" }
            }
            $validation=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli validate --project $dir 2>&1
            if ($LASTEXITCODE -ne 1 -or !($validation -match 'Starter changed: Program.cs')) { throw 'Expected edited source rejection' }
            Invoke-Checked $cli @('build','--project',$dir,'--apply')
            Invoke-Checked $cli @('run','--project',$dir,'--run-local','--smoke')
            # The search adapter fits our own starter.
            $plan=(Invoke-Checked $cli @('add','search','--integrate','--project',$dir,'--plan')) -join "`n"
            if ($plan -notmatch 'Plan ID: ([A-F0-9]{64})') { throw 'No integration plan for the .NET starter' }
            Invoke-Checked $cli @('add','search','--integrate','--project',$dir,'--apply','--expected-plan',$Matches[1])
            [IO.File]::WriteAllText($source,$edited+"`nstatic class Uses { public static object Find() => Lait.Integration.LocalSearch.Find(`"box`", new[] { `"Blue box`" }); }`n")
            Invoke-Checked "$dir/build.ps1" @()
            [IO.File]::WriteAllText($source,$edited)
            'PASS: edited notice, failed and automatic rebuilds, build and run after edits, and an added search adapter.'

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
    # The Ollama and LM Studio app, with a made-up server.
    $dir="$root/server app"
    Invoke-Checked $cli @('new','summarize','--framework','server','--destination',$dir,'--apply')
    Invoke-Checked "$dir/test.ps1" @()
    $start=[Diagnostics.ProcessStartInfo]::new((Get-Command node -CommandType Application | Select-Object -First 1).Source)
    $start.ArgumentList.Add("$repo/src/LocalServer/fake-server.mjs"); $start.RedirectStandardOutput=$true; $start.UseShellExecute=$false
    $fake=[Diagnostics.Process]::Start($start)
    try {
        $port=$fake.StandardOutput.ReadLine()
        function Ask([int]$Code,[string]$Pattern,[string[]]$Tokens) {
            $out=(& "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$dir/run.ps1" @Tokens 2>&1) -join "`n"
            if ($LASTEXITCODE -ne $Code -or $out -notmatch $Pattern) { throw "Server app: $Tokens gave $LASTEXITCODE and $out" }
        }
        Ask 3 'did not answer on port 1' @('check','--port','1')
        [IO.File]::WriteAllText("$dir/model.json",(@{app='LM Studio';port=[int]$port;model='';file='Good-Q4_K_M.gguf'} | ConvertTo-Json))
        Ask 0 'Using good\.(.|\n)*good answered: 1 user false' @('check')
        # LM Studio offers three names when it has two versions of a model. The file says which one.
        [IO.File]::WriteAllText("$dir/model.json",(@{app='LM Studio';port=[int]$port;model='';file='Pair-Q8_0.gguf'} | ConvertTo-Json))
        Ask 0 'Using pair@q8_0\.' @('check')
        # Two versions, and the file is neither of them: list the chat models and stop.
        [IO.File]::WriteAllText("$dir/model.json",(@{app='LM Studio';port=[int]$port;model='';file='Pair-Q6_K.gguf'} | ConvertTo-Json))
        Ask 3 'Choose one of these names(.|\n)*pair@q4_k_m\n +pair@q8_0$' @('check')
        [IO.File]::WriteAllText("$dir/model.json",(@{app='LM Studio';port=[int]$port;model='';file='Good-Q4_K_M.gguf'} | ConvertTo-Json))
        Ask 0 'false: Name a herb' @('ask','Name a herb')
        Ask 0 'not shorter than your text(.|\n)*swapped names' @('summarize',"$dir/sample.txt")
        Ask 4 'No complete summary' @('summarize',"$dir/sample.txt",'--model','cut')
        Ask 4 'No complete summary(.|\n)*probably dropped the start' @('summarize',"$dir/sample.txt",'--model','dropped')
        Ask 4 'used good instead' @('check','--model','swapped')
        Ask 5 'answered 500' @('check','--model','fails')
        Ask 3 'does not list nope' @('check','--model','nope')
        # Comparing models keeps notes, summaries and file names out of the output unless asked.
        $notes=(New-Item -ItemType Directory -Path "$root/notes").FullName
        [IO.File]::WriteAllText("$notes/Private name.txt",'Do not sell the barn.')
        $compare=@('evaluate','summarize','--project',$dir,'--model','good','--notes',$notes)
        $plain=(Invoke-Checked $cli ($compare+'--run-local'+'--destination'+"$root/plain.json") 6>&1) -join "`n"
        if (($plain+[IO.File]::ReadAllText("$root/plain.json")) -match 'barn|Private name' -or $plain -notmatch 'read +note 1 ') { throw "Private text in the default report: $plain" }
        $full=(Invoke-Checked $cli ($compare+'--run-local'+'--show-text') 6>&1) -join "`n"
        if ($full -notmatch 'Note: +Do not sell the barn' -or $full -notmatch 'Private name') { throw 'Missing note text after --show-text' }
        if ((Invoke-Checked $cli $compare) -notmatch 'summarize the notes in .*totals only') { throw 'The preview must describe the chosen notes' }
        [IO.File]::WriteAllText("$dir/model.json",'{"port":0}'); Ask 2 'model.json' @('check')
    } finally { if (!$fake.HasExited) { $fake.Kill() }; $fake.Dispose() }
    'PASS: Ollama and LM Studio app with a made-up server.'
    "PASS: $($cases.Count) independent external builds and smoke checks; no live model."
} finally {
    $env:LAIT_MODEL,$env:LAIT_ELECTRON=$oldModel,$oldElectron
    Remove-Item -LiteralPath $root -Recurse -Force
}
