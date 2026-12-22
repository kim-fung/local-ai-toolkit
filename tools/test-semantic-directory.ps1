#Requires -Version 7.4
$ErrorActionPreference='Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    'SKIPPED: semantic directory checks require Windows x64.'
    exit 0
}
. "$PSScriptRoot/../examples/pretrained/assets.ps1"
$runner="$PSScriptRoot/../examples/node-semantic/test.ps1"
$root=Join-Path ([IO.Path]::GetTempPath()) "pack-$([guid]::NewGuid())"
function Expect-Blocked($reason, [string[]]$options) {
    $out=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $runner @options 2>&1
    if ($LASTEXITCODE -ne 2 -or $out -cnotcontains "BLOCKED: $reason" -or ($out -join '').Contains($root)) {
        throw "Expected a redacted refusal: $reason"
    }
}
$null=New-Item -Type Directory -Path $root
try {
    $run=@('-RunLocal','-Directory',$root)
    Expect-Blocked 'use -RunLocal and optional -Directory PATH' @('-RunL','-Directory',$root)
    Expect-Blocked '-Directory requires -RunLocal' @('-Directory',$root)
    Expect-Blocked 'expected an existing absolute local directory' @('-RunLocal','-Directory','relative')
    Expect-Blocked 'missing graph: minilm.onnx' $run
    $null=New-Item -Type File -Path "$root/source"
    $null=New-Item -Type HardLink -Path "$root/minilm.onnx" -Target "$root/source"
    Expect-Blocked 'unsafe asset: minilm.onnx' $run
    Remove-Item -LiteralPath "$root/source"
    Expect-Blocked 'size mismatch: minilm.onnx' $run
    foreach ($pin in Select-Assets Retrieval) {
        if ($pin.name -eq 'vocab.txt') { Expect-Blocked 'missing vocabulary: vocab.txt' $run }
        $file=[IO.File]::Create("$root/$($pin.name)")
        try { $file.SetLength($pin.bytes) } finally { $file.Dispose() }
    }
    Expect-Blocked 'digest mismatch: minilm.onnx' $run
    'PASS: semantic directory consent, missing, linked, size and digest refusals.'
} finally { Remove-Item -LiteralPath $root -Recurse -Force }
