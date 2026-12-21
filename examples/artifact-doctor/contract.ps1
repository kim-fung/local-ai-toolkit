#Requires -Version 7.0
# Application expectations from pretrained/Vision.cs and Retrieval.cs. Keep
# these independent of the measured signatures, including for the pair.
function Get-Contract($Task) {
    if ($Task -eq 'Vision') {
        return @{
            Model='mobilenetv2-12.onnx'; Companion='synset.txt'; Entries=1000
            Inputs=@('input:float32[batch_size,3,224,224]')
            Outputs=@('output:float32[batch_size,1000]')
            Preprocess='RGB NCHW /255 mean=0.485,0.456,0.406 std=0.229,0.224,0.225'
        }
    }
    $app = @{
        Model='minilm.onnx'; Companion='vocab.txt'; Entries=30522
        Inputs=@('input_ids:int64[batch_size,sequence_length]',
                 'attention_mask:int64[batch_size,sequence_length]',
                 'token_type_ids:int64[batch_size,sequence_length]')
        Outputs=@('last_hidden_state:float32[batch_size,sequence_length,384]')
        Preprocess='uncased English WordPiece limit=256 CLS=101 SEP=102; masked mean + L2'
    }
    if ($Task -eq 'Compact') {$app.Model='minilm-avx2.onnx'}
    if ($Task -eq 'Compare') {$app.Pair='minilm-avx2.onnx'}
    $app
}

function Assert-Contract($Expected, $Actual, $Context) {
    foreach ($key in $Actual.psbase.Keys) {
        if (!$Expected.ContainsKey($key)) {throw "${Context}: remove unexpected field $key"}
    }
    foreach ($key in 'Model','Pair','Companion','Entries','Preprocess','Inputs','Outputs') {
        if (!$Expected.ContainsKey($key)) {continue}
        $want = @($Expected[$key] | Sort-Object -CaseSensitive)
        $got = @($Actual[$key] | Sort-Object -CaseSensitive)
        $fix = "${Context}: set $key to $($want -join '; ')"
        if ($got.Count -ne $want.Count) {throw $fix}
        for ($j=0; $j -lt $want.Count; $j++) {
            if ($got[$j] -isnot [string] -and $got[$j] -isnot [int] -or
                [string]$got[$j] -cne [string]$want[$j]) {throw $fix}
        }
    }
}

function Assert-Companion($Contract, [string[]]$Lines) {
    if ($Lines.Length -ne $Contract.Entries) {
        throw "Restore pinned $($Contract.Companion): expected $($Contract.Entries) lines"
    }
    if ($Contract.Companion -eq 'synset.txt') {
        if ($Lines[0] -cnotmatch '^n01440764 ' -or $Lines[-1] -cnotmatch '^n15075141 ') {
            throw 'Restore synset.txt in ImageNet class order'
        }
    } elseif (($Lines[0,100,101,102,103,7592,2088] -join ' ') -cne '[PAD] [UNK] [CLS] [SEP] [MASK] hello world') {
        throw 'Restore vocab.txt in uncased WordPiece ID order'
    }
}
