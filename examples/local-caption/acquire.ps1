#Requires -Version 7.0
[CmdletBinding()]param([switch]$Download)
. "$PSScriptRoot/assets.ps1"
if (!$Download) { Block 'review README and explicitly select -Download' }
Assert-LocalRuntimePath $root
[void][IO.Directory]::CreateDirectory($root)
$ledger="$root/reservations.txt"
Assert-LocalRuntimePath $ledger
if ((Test-Path -LiteralPath $ledger) -and (Get-Item -Force -LiteralPath $ledger).LinkType) { Block 'linked ledger' }
$lock=[IO.File]::Open($ledger,'OpenOrCreate','ReadWrite','None')
$client=[Net.Http.HttpClient]::new()
$client.Timeout=[TimeSpan]::FromMinutes(10)
try {
    $reader=[IO.StreamReader]::new($lock,[Text.Encoding]::ASCII,$false,1024,$true)
    $total=0L
    while ($null -ne ($line=$reader.ReadLine())) {
        if ($line -notmatch '^(\d+) (\S+)$' -or $files[$Matches[2]][0] -ne [long]$Matches[1]) { Block 'invalid ledger' }
        $total+=[long]$Matches[1]
    }
    $reader.Dispose()
    foreach ($name in $files.Keys) {
        $spec=$files[$name]; $path="$root/$name"
        Assert-LocalRuntimePath $path
        if (Test-Path -LiteralPath $path) { CheckFile $path $spec; continue }
        $total+=$spec[0]
        if ($total -gt 1500000000) { Block 'reservation limit exceeded' }
        $lock.Write([Text.Encoding]::ASCII.GetBytes("$($spec[0]) $name`n"))
        $lock.Flush($true)
        Write-Host "Reserved $($spec[0]) for $name; cumulative $total"
        $remote=if ($name.EndsWith('.onnx')) {"onnx/$name"} else {$name}
        $uri="https://huggingface.co/Xenova/vit-gpt2-image-captioning/resolve/$revision/$remote"
        $tmp="$root/$([guid]::NewGuid()).part"
        $out=[IO.File]::Open($tmp,'CreateNew','Write','None')
        try {
            try {
                $response=$client.GetAsync($uri,[Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
                try {
                    if ([int]$response.StatusCode -ne 200) { Block "HTTP $([int]$response.StatusCode)" }
                    $stream=$response.Content.ReadAsStream()
                    $buffer=[byte[]]::new(65536)
                    while ($out.Length -lt $spec[0]) {
                        $count=$stream.Read($buffer,0,[Math]::Min($buffer.Length,[int]($spec[0]-$out.Length)))
                        if (!$count) { Block 'truncated asset' }
                        $out.Write($buffer,0,$count)
                    }
                } finally { $response.Dispose() }
            } finally { $out.Dispose() }
            CheckFile $tmp $spec
            [IO.File]::Move($tmp,$path)
        } finally { [IO.File]::Delete($tmp) }
    }
} finally { $client.Dispose(); $lock.Dispose() }
