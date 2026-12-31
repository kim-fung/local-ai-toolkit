#Requires -Version 7.0
[CmdletBinding(PositionalBinding=$false)]
param([switch]$RunLocal)
# Guard tests only. No real cache, compiler or model is needed.
$ErrorActionPreference='Stop'
$runner="$PSScriptRoot/run.ps1"
$pins=Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/pins.psd1"
if($pins.Count -ne 3){throw 'Unexpected model count'}
$root=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/qwen-controls-$([guid]::NewGuid())"
$prior=$env:USERPROFILE
$priorTemp=$env:TEMP
$x64=$IsWindows -and [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -eq 'X64'
try {
    New-Item -ItemType Directory -Path $root | Out-Null
    $env:USERPROFILE=$root
    if ($x64) {
        $env:TEMP=$root
        $pack=New-Item -ItemType Directory -Path "$root/local-ai-toolkit/models"
        foreach ($mode in 'Knowledge','Conversation') {
            $output=& $runner -Model Medium -Mode $mode -RunLocal
            if ($LASTEXITCODE -ne 2 -or $output -notmatch 'missing or unverified MiniLM') {throw 'MiniLM guard failed'}
            [IO.File]::WriteAllText("$pack/minilm.onnx",'invalid synthetic asset')
            [IO.File]::WriteAllText("$pack/vocab.txt",'invalid synthetic asset')
        }
        $env:TEMP=$priorTemp
    }
    foreach($id in 'Small','Medium','Hybrid'){
        $entry=$pins[$id]
        if($entry.Folder -cnotmatch '^qwen[0-9a-z.-]+/v[1-9]$'){throw 'Unexpected layout'}
        $files=@('genai_config.json','model.onnx','tokenizer.json')
        if($id -ne 'Medium'){$files+='model.onnx.data'}
        if(Compare-Object $files @($entry.Files.Keys) -CaseSensitive){throw 'Wrong allowlist'}
        foreach($digest in $entry.Files.Values){if($digest -cnotmatch '^[A-F0-9]{64}$'){throw 'Invalid pin'}}
        $output=& $runner -Model $id -Mode Generate
        if($LASTEXITCODE -ne 2 -or $output -notmatch 'opt-in required'){throw 'Missing opt-in refusal'}
        if(!$x64){continue}
        $output=& $runner -Model $id -Mode Generate -RunLocal
        if($LASTEXITCODE -ne 2 -or $output -notmatch 'missing .*no acquisition'){throw 'Missing file gate'}
        $fake=New-Item -ItemType Directory -Path "$root/.foundry/cache/models/Microsoft/$($entry.Folder)"
        foreach($name in $files){ [IO.File]::WriteAllText("$fake/$name",'invalid synthetic asset') }
        $output=& $runner -Model $id -Mode Inspect -RunLocal
        if($LASTEXITCODE -ne 2 -or $output -notmatch 'unverified'){throw 'Invalid digest accepted'}
    }
} finally {
    $env:TEMP=$priorTemp
    $env:USERPROFILE=$prior
    if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force}
}
"PASS: Qwen opt-in$(if ($x64) {', layout and synthetic cache guards'} else {' and layout. Skipped: cache guards, which need Windows x64'}); no real model opened."
if ($RunLocal) {
    # Explicit opt-in: pin the recorded outcomes, including the known exact-copy miss.
    foreach($id in 'Small','Medium','Hybrid') {
        $lines=@(& pwsh -NoProfile -NonInteractive -File $runner -RunLocal -Mode Generate -Model $id)
        $status=$LASTEXITCODE
        if ($status -eq 2) {"BLOCKED: $id generation prerequisites"; exit 2}
        $expected=if($id -eq 'Small'){'Maple'}else{'MAPLE'}
        $expectedStatus=if($id -eq 'Small'){1}else{0}
        if ($status -ne $expectedStatus -or @($lines -cmatch "^copy generated=\d+ .* \| $expected$").Count -ne 1 -or
            @($lines -cmatch '^garden generated=\d+ .* \| .+').Count -ne 1 -or
            @($lines -cmatch '^orbit generated=\d+ .* \| .+').Count -ne 1 -or
            $lines[-1] -cnotmatch '^Completed three synthetic generations;') {throw "$id generation differs from recorded result. Review manually."}
        "$id reproduced observed copy=$expected and two completed drafts. Quality review required."
        $lines -cmatch '^(garden|orbit) generated='
    }
}
exit 0
