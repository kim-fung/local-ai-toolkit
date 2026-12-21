#Requires -Version 7.0
# Narrow onnx.proto reader for the digest-verified exports only. Skip weights
# and nodes by length. Every nested message is bounded by its parent.
function Read-Varint($Stream, $End) {
    $value = 0L
    for ($shift=0; $shift -lt 63 -and $Stream.Position -lt $End; $shift+=7) {
        $b = $Stream.ReadByte()
        $value = $value -bor ([long]($b -band 127) -shl $shift)
        if ($b -lt 128) { return $value }
    }
    throw 'Invalid ONNX integer'
}

function Read-Fields($Stream, $Message, [int[]]$Select) {
    $Stream.Position = $Message.Start
    while ($Stream.Position -lt $Message.End) {
        $tag = Read-Varint $Stream $Message.End
        $id = $tag -shr 3
        switch ($tag -band 7) {
            0 { $value = Read-Varint $Stream $Message.End; $size = 0 }
            2 { $size = Read-Varint $Stream $Message.End; $value = $null }
            default { throw 'Unsupported ONNX field encoding' }
        }
        if ($size -gt $Message.End - $Stream.Position) { throw 'Truncated ONNX field' }
        $end = $Stream.Position + $size
        if ($id -in $Select) {
            [pscustomobject]@{Id=$id; Start=$Stream.Position; End=$end; Value=$value}
        }
        $Stream.Position = $end
    }
}

function Read-Name($Stream, $Field) {
    $Stream.Position = $Field.Start
    $bytes = [byte[]]::new($Field.End - $Field.Start)
    if ($Stream.Read($bytes,0,$bytes.Length) -ne $bytes.Length) {throw 'Truncated name'}
    [Text.Encoding]::UTF8.GetString($bytes)
}

function Read-Ports($Stream) {
    $model = @{Start=0; End=$Stream.Length}
    $graph = Read-Fields $Stream $model 7
    foreach ($port in Read-Fields $Stream $graph 11,12) {
        $name = Read-Name $Stream (Read-Fields $Stream $port 1)
        $type = Read-Fields $Stream $port 2
        $tensor = Read-Fields $Stream $type 1
        $element = switch ((Read-Fields $Stream $tensor 1).Value) {
            1 {'float32'} 7 {'int64'} default {throw 'Unsupported tensor type'}
        }
        $shape = Read-Fields $Stream $tensor 2
        $dims = foreach ($dim in Read-Fields $Stream $shape 1) {
            $axis = Read-Fields $Stream $dim 1,2
            if ($axis.Id -eq 1) {$axis.Value} else {Read-Name $Stream $axis}
        }
        [pscustomobject]@{Id=$port.Id; Signature="${name}:${element}[$($dims -join ',')]"}
    }
}
