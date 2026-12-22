#Requires -Version 7.0
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../ort-runtime.ps1"
function Block($reason) { throw "Caption blocked: $reason" }
$root="$PSScriptRoot/.assets"
$revision='077550ae0729f9af280c9d885ea9b0380fc8e815'
$files=[ordered]@{
    'preprocessor_config.json'=@(378,'76304E9A1DEB0D5F78349A57AD9D8057F36476C29BD292E907E2E8C451C93E9D')
    'generation_config.json'=@(184,'997E1F943576EDCC46E1B93078EC0E72054A62B4C7F521DA42A1EAB43C4C1D0C')
    'config.json'=@(4888,'F65C81039A672962D686F71EE0242F0C89DC020A0E3F193A989A696BF3F9515E')
    'vocab.json'=@(798156,'3BA3C3109FF33976C4BD966589C11EE14FCAA1F4C9E5E154C2ED7F99D80709E7')
    'encoder_model_quantized.onnx'=@(87453213,'6f6e2e27c11303cf533682184543333e7ecb930a734197a0272a1e408aba2766')
    'decoder_model_quantized.onnx'=@(156278186,'4cd3a527b1acd9893dec2ef8f02b5e759c0365e365976a2f44313c6095a8a256')
}
function CheckFile($path,$spec) {
    Assert-LocalRuntimePath $path
    if (![IO.File]::Exists($path)) { Block 'missing local asset' }
    $item=Get-Item -LiteralPath $path -Force
    if ($item.LinkType -or $item.PSIsContainer -or $item.Length -ne $spec[0]) { Block 'unexpected file type or size' }
    $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if ($digest -ne $spec[1]) { Block 'digest mismatch' }
}
function Copy-CaptionAssets([string]$Destination) {
    Assert-LocalRuntimePath $Destination
    foreach ($name in $files.Keys) {
        CheckFile "$root/$name" $files[$name]
        [IO.File]::Copy("$root/$name","$Destination/$name",$false)
        CheckFile "$Destination/$name" $files[$name]
    }
}
