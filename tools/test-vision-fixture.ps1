#Requires -Version 7.4
# Run with -Generate to print the original PNG as base64; omit it to verify Program.cs.
# Everything is built in memory from one opaque red pixel. No image assets or codecs.
param([switch]$Generate)
$ErrorActionPreference = 'Stop'

function BigEndian([uint32]$value) {
    [byte[]]@( ($value -shr 24), (($value -shr 16) -band 255), (($value -shr 8) -band 255), ($value -band 255) )
}

function Chunk([string]$name, [byte[]]$data) {
    $body = [Text.Encoding]::ASCII.GetBytes($name) + $data
    $crc = 0xffffffffu
    foreach ($byte in $body) {
        $crc = $crc -bxor $byte
        for ($i = 0; $i -lt 8; $i++) {
            if ($crc -band 1) { $crc = ($crc -shr 1) -bxor 0xedb88320u }
            else { $crc = $crc -shr 1 }
        }
    }
    BigEndian $data.Length
    $body
    BigEndian ($crc -bxor 0xffffffffu)
}

[byte[]]$row = @(0) + @(255, 0, 0, 255) * 64 # PNG filter None, RGBA8
$a = 1; $b = 0
foreach ($byte in ($row * 64)) {
    $a = ($a + $byte) % 65521
    $b = ($b + $a) % 65521
}

# RFC 1951 fixed Huffman block, in transmission order, independent of compressor version.
$bits = '110' # final, fixed
foreach ($byte in $row[0..4]) {
    if ($byte -eq 0) { $bits += '00110000' } else { $bits += '111111111' }
}
# Length symbol 284 (227 + five little-endian extra bits), then distance code and extras.
$bits += '11000100' + '10011' + '00011' # copy 252 bytes from 4 back
$bits += ('11000100' + '01111' + '10000' + '0000000') * 63 # copy previous 257-byte row
$bits += '0000000' # end of block
$payload = [byte[]]::new([math]::Ceiling($bits.Length / 8))
for ($i = 0; $i -lt $bits.Length; $i++) {
    if ($bits[$i] -eq '1') { $payload[$i -shr 3] += 1 -shl ($i % 8) }
}
[byte[]]$zlib = @(120, 1) + $payload + (BigEndian ($b * 65536L + $a))
[byte[]]$png = @(
    137, 80, 78, 71, 13, 10, 26, 10
    Chunk IHDR ((BigEndian 64) + (BigEndian 64) + @(8, 6, 0, 0, 0))
    Chunk IDAT $zlib
    Chunk IEND @()
)
if ($Generate) { return [Convert]::ToBase64String($png) }

$source = Get-Content -Raw -LiteralPath "$PSScriptRoot/../templates/dotnet/Program.cs"
if ($source -cnotmatch 'const string image = "([^"]+)";') { throw 'Missing vision fixture' }
$actual = [Convert]::FromBase64String($Matches[1])
if (![Linq.Enumerable]::SequenceEqual($actual, $png)) { throw 'Vision fixture differs from generated PNG' }
if ([Convert]::ToHexString($actual, 16, 10) -cne '00000040000000400806') { throw 'Expected 64x64 RGBA8' }

# Signature + IHDR + IDAT length/type = 41 bytes; CRC + IEND = 16 bytes.
$stream = [IO.MemoryStream]::new($actual, 41, $actual.Length - 57)
$decoder = [IO.Compression.ZLibStream]::new($stream, [IO.Compression.CompressionMode]::Decompress)
try {
    for ($y = 0; $y -lt 64; $y++) {
        if ($decoder.ReadByte() -ne 0) { throw "Unexpected filter at row $y" }
        for ($x = 0; $x -lt 64; $x++) {
            if ($decoder.ReadByte() -ne 255 -or $decoder.ReadByte() -ne 0 -or
                $decoder.ReadByte() -ne 0 -or $decoder.ReadByte() -ne 255) { throw "Expected opaque red at $x,$y" }
        }
    }
    if ($decoder.ReadByte() -ne -1) { throw 'Extra pixel data' }
} finally { $decoder.Dispose(); $stream.Dispose() }
'PASS: reproducible 64x64 opaque red vision PNG'
