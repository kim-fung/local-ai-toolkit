#Requires -Version 7.0
# No downloads by default. The checkout and manifest must be reviewed together.
function Read-AssetPlan {
    $items = @(Get-Content -LiteralPath "$PSScriptRoot/assets.json" -Raw | ConvertFrom-Json)
    $expected = @{ 'mobilenetv2-12.onnx'='Vision'; 'synset.txt'='Vision'; 'minilm.onnx'='Retrieval'; 'minilm-avx2.onnx'='Compact'; 'vocab.txt'='Retrieval' }
    foreach ($item in $items) {
        if ($item.name -isnot [string] -or $item.name -cnotin $expected.Keys -or
            $item.task -isnot [string] -or $item.task -cne $expected[$item.name] -or
            $item.bytes -isnot [long] -or $item.bytes -le 0 -or $item.bytes -gt 100000000 -or
            $item.sha256 -isnot [string] -or $item.sha256 -cnotmatch '\A[A-F0-9]{64}\z' -or
            $item.source -isnot [string] -or $item.source -cnotmatch '\Ahttps://(?:huggingface\.co/[-A-Za-z0-9._]+/[-A-Za-z0-9._]+/(?:resolve|raw)|raw\.githubusercontent\.com/onnx/models)/[a-f0-9]{40}/[-A-Za-z0-9._/]+\z' -or
            $item.source.Contains('..') -or !($item.terms -is [string] -and $item.terms.Trim())) { throw 'Invalid asset plan' }
        $expected.Remove($item.name)
    }
    if ($expected.Count -or ($items | Measure-Object bytes -Sum).Sum -gt 250000000) {throw 'Unexpected artifact set or budget'}
    $items
}

function Select-Assets([string]$Task) {
    Read-AssetPlan | Where-Object {
        $Task -eq 'All' -or $Task -eq $_.task -or ($Task -eq 'Compact' -and $_.name -eq 'vocab.txt') -or
            ($Task -eq 'Compare' -and $_.task -in 'Retrieval','Compact')
    }
}

function Resolve-AssetRoot([string]$Folder) {
    if (!$Folder.Trim() -or $Folder -match '^[\\/]{2}' -or $PWD.Provider.Name -ne 'FileSystem') {throw 'Select a local evaluation folder'}
    $path=[IO.Path]::GetFullPath($Folder,$PWD.ProviderPath)
    if ($IsWindows -and ($path -notmatch '^[a-z]:\\.+' -or $path.Substring(2) -match ':|~|[. ](\\|$)' -or [IO.DriveInfo]::new($path.Substring(0,3)).DriveType -ne 'Fixed')) {throw 'Choose a fixed local drive without aliases'}
    $repo=[IO.Path]::GetFullPath("$PSScriptRoot/../..").TrimEnd('\','/')
    $at=[IO.Path]::GetPathRoot($path)
    foreach($part in $path.Substring($at.Length).Split([IO.Path]::DirectorySeparatorChar,[StringSplitOptions]::RemoveEmptyEntries)){
        $at=[IO.Path]::Combine($at,$part)
        if ($at -eq $repo) {throw 'Use a directory outside this checkout'}
        # Stop before descending through a link, offline folder or recall placeholder.
        try { $attrs=[IO.File]::GetAttributes($at) }
        catch [IO.FileNotFoundException],[IO.DirectoryNotFoundException] { break }
        if ([int]$attrs -band 0x441400) { throw 'Linked asset directory or offline folder' }
        if (!($attrs -band [IO.FileAttributes]::Directory)) {throw 'Expected asset directory'}
    }
    $path
}

function Assert-Asset($Item,[string]$Path) {
    $file=Get-Item -Force -LiteralPath $Path -ErrorAction SilentlyContinue
    if (!$file) {throw "Missing: $($Item.name)"}
    if ($file.PSIsContainer -or ([int]$file.Attributes -band 0x441400) -or $file.LinkType -or $file.Length -ne $Item.bytes) {throw "Wrong type or size: $($Item.name)"}
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -cne $Item.sha256) {throw "Wrong digest: $($Item.name)"}
}

function Copy-ExactPayload($Stream,$File,[long]$Bytes,$Token) {
    $buffer=[byte[]]::new(65536)
    $remaining=$Bytes
    while ($remaining -gt 0) {
        $take=[int][math]::Min([long]$buffer.Length,$remaining)
        $n=$Stream.ReadAsync($buffer,0,$take,$Token).GetAwaiter().GetResult()
        if (!$n) {throw 'Short response'}
        $File.Write($buffer,0,$n)
        $remaining-=$n
    }
    if ($Stream.ReadAsync($buffer,0,1,$Token).GetAwaiter().GetResult() -ne 0) {throw 'Excess response'}
}
