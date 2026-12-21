#Requires -Version 7.0
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/metadata.ps1"
. "$PSScriptRoot/contract.ps1"

function Check-Run($Task, $App, $Code, $Pattern, [switch]$Real) {
    $result = (& "$PSScriptRoot/run.ps1" -Task $Task -App $App -RunLocal:$Real) -join "`n"
    if ($LASTEXITCODE -ne $Code -or $result -cnotmatch $Pattern) {
        throw "Expected exit $Code and $Pattern for ${Task}; got $LASTEXITCODE $result"
    }
    if ($Real) {$result}
}

Check-Run Vision @{} 2 '^BLOCKED: use -RunLocal'
Check-Run Vision @{Inputs='Input:float32[batch_size,3,224,224]'} 2 'set Inputs to input:'
Check-Run Vision @{Inputs='input:uint8[batch_size,3,224,224]'} 2 'set Inputs to input:float32'
Check-Run Vision @{Inputs='input:float32[batch_size,224,224,3]'} 2 'set Inputs .*3,224,224'
Check-Run Vision @{Outputs='output:float32[batch_size,1001]'} 2 'set Outputs .*1000'
Check-Run Vision @{Entries=1001} 2 'set Entries to 1000'
Check-Run Vision @{Preprocess='BGR'} 2 'set Preprocess to RGB NCHW'
Check-Run Retrieval @{Companion='synset.txt'} 2 'set Companion to vocab.txt'
Check-Run Retrieval @{Inputs=@('input_ids:int64[batch_size,sequence_length]')} 2 'set Inputs .*attention_mask.*token_type_ids'
Check-Run Retrieval @{Outputs='last_hidden_state:float32[batch_size,sequence_length,768]'} 2 'set Outputs .*384'
Check-Run Compact @{Preprocess='cased'} 2 'set Preprocess to uncased'
Check-Run Compact @{Model='minilm.onnx'} 2 'set Model to minilm-avx2.onnx'
Check-Run Compare @{Pair='minilm.onnx'} 2 'set Pair to minilm-avx2.onnx'
Check-Run Vision @{Keys=@(); Preprocess='BGR'} 2 'remove unexpected field Keys$'
Check-Run Compare @{kEyS=@('Model'); Model='minilm.onnx'; Pair='minilm.onnx'} 2 'remove unexpected field kEyS$'
Check-Run Retrieval @{Keys=$null} 2 'remove unexpected field Keys$'

# Minimal ModelProto: graph with one input x, int64[N,384]. Exercise
# multi-byte varints, dynamic axes and length bounds without staged files.
$bytes = [byte[]](58,23,90,21,10,1,120,18,16,10,14,8,7,18,10,10,3,18,1,78,10,3,8,128,3)
$stream = [IO.MemoryStream]::new($bytes)
try {
    $port = Read-Ports $stream
    if ($port.Id -ne 11 -or $port.Signature -cne 'x:int64[N,384]') {throw 'Wrong input metadata'}
    $stream.SetLength($bytes.Length-1)
    try {Read-Ports $stream; throw 'Accepted short graph'}
    catch {if ($_.Exception.Message -ne 'Truncated ONNX field') {throw}}
} finally {$stream.Dispose()}
foreach ($task in 'Vision','Retrieval') {
    $contract = Get-Contract $task
    try {Assert-Companion $contract ([string[]]::new($contract.Entries)); throw 'Accepted wrong ordering'}
    catch {if ($_.Exception.Message -notmatch '^Restore .* order') {throw}}
}
Write-Output 'PASS: opt-in gate, 15 wrong configurations, graph decoding, truncation and companion order'
if ($RunLocal) {
    Check-Run Vision @{} 0 '(?s)1000 entries.*224,224.*PASS: Vision' -Real
    Check-Run Retrieval @{} 0 '(?s)30522 entries.*384.*PASS: Retrieval' -Real
    Check-Run Compact @{} 0 '(?s)minilm-avx2.onnx.*384.*PASS: Compact' -Real
    Check-Run Compare @{} 0 '(?s)minilm.onnx.*minilm-avx2.onnx.*PASS: Compare' -Real
}
exit 0
