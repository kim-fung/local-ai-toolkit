#Requires -Version 7.0
param([switch]$RunLocal,[string]$Directory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/assets.ps1"
$acquire="$PSScriptRoot/acquire.ps1"
$run="$PSScriptRoot/run.ps1"
function Reject([scriptblock]$Action,[string]$Reason){
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message.StartsWith($Reason)) {return}
        throw
    }
    throw "Expected refusal: $Reason"
}
function Check-Run([string[]]$Arguments,[int]$Expected,[string]$Pattern){
    $lines=& pwsh -NoProfile -NonInteractive -File $run @Arguments
    if ($LASTEXITCODE -ne $Expected -or ($lines -join "`n") -notmatch $Pattern) {throw "Unexpected exit $LASTEXITCODE or output: $lines"}
    $lines
}
$sizes=@{Vision=13996246;Retrieval=90636722;Compact=23278297;Compare=113683511;All=127679757}
foreach($task in $sizes.Keys){
    $sum=(Select-Assets $task | Measure-Object bytes -Sum).Sum
    if ($sum -ne $sizes[$task]) {throw "Budget drift for $task"}
}
$fixture=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/asset-check-$([guid]::NewGuid())"
$null=Resolve-AssetRoot $fixture
Reject {Resolve-AssetRoot $PSScriptRoot} 'Use a directory outside'
Reject {Resolve-AssetRoot '//example.invalid/no'} 'Select a local'
& $acquire -Directory $fixture -Task All | Out-Null
Reject {& $acquire -Directory $fixture -Task Vision -MaxBytes 13996245} 'Missing assets exceed'
if(Test-Path -LiteralPath $fixture){throw 'Preview created a directory'}
Check-Run @('-Directory',$fixture) 2 'opt-in required'
foreach($length in 65535,65536,65537){
    $source=[IO.MemoryStream]::new([byte[]]::new($length))
    $dest=[IO.MemoryStream]::new()
    try {
        $copy={Copy-ExactPayload $source $dest 65536 ([Threading.CancellationToken]::None)}
        if ($length -lt 65536) {Reject $copy 'Short response'}
        elseif ($length -gt 65536) {Reject $copy 'Excess response'}
        else { & $copy; if($dest.Length -ne 65536){throw 'Incomplete copy'} }
    } finally { $source.Dispose(); $dest.Dispose() }
}
New-Item -ItemType Directory -Path $fixture | Out-Null
try {
    $small=Join-Path $fixture 'synset.txt'
    $meta=@{name='synset.txt';bytes=3;sha256='BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'}
    Reject {Assert-Asset $meta $small} 'Missing:'
    [IO.File]::WriteAllText($small,'abc')
    Assert-Asset $meta $small
    [IO.File]::WriteAllText($small,'bac')
    Reject {Assert-Asset $meta $small} 'Wrong digest:'
    Reject {& $acquire -Directory $fixture -Task Vision} 'Wrong type or size:'
    [IO.File]::WriteAllBytes($small,[byte[]]::new(31675))
    Reject {& $acquire -Directory $fixture -Task Vision} 'Wrong digest:'
    [IO.File]::WriteAllText("$fixture/.partial-test",'interrupted')
    Reject {& $acquire -Directory $fixture} 'Interrupted download'
    if ($IsWindows) {
        $link=Join-Path $fixture 'alias'
        $nested=New-Item -ItemType Directory -Path "$fixture/nested"
        New-Item -ItemType Junction -Path $link -Target $nested.FullName | Out-Null
        try {Reject {Resolve-AssetRoot "$link/missing"} 'Linked asset'}
        finally {[IO.Directory]::Delete($link)}
    }
    if ($RunLocal) {
        if (!$Directory) {throw 'Supply approved -Directory with -RunLocal'}
        Check-Run @('-RunLocal','-Directory',$fixture) 2 'Missing: mobilenetv2-12.onnx'
        Check-Run @('-SelfTest','-RunLocal') 0 'PASS: local preprocessing'
        foreach($task in 'Vision','Retrieval','Compact','Compare') {
            $pattern=switch($task){'Vision'{'Drawing regression top-5: 2/2'} 'Compare'{'vectors=11 .*pairs=30 .*top1Agreement=5/5'} default {'semantic=5/5 lexical=4/5'}}
            Check-Run @('-Directory',$Directory,'-Task',$task,'-RunLocal') 0 $pattern
        }
        $query='Where should I leave my car to charge?'
        $hits=$query | & pwsh -NoProfile -File $run -Directory $Directory -Task Compact -RunLocal -Ask
        if($LASTEXITCODE -or $hits[-3] -notmatch '^parking cosine=' -or ($hits -join "`n").Contains($query)) {throw 'Unexpected query result'}
        $image=Join-Path $fixture 'plain.ppm'
        $bytes=[byte[]]::new(150543)
        [Text.Encoding]::ASCII.GetBytes("P6`n224 224`n255`n").CopyTo($bytes,0)
        [IO.File]::WriteAllBytes($image,$bytes)
        Check-Run @('-RunLocal','-Directory',$Directory,'-ImageFile',$image) 0 '(?m)^\[\d+\] .*softmax='
        [IO.File]::WriteAllText($image,'P6')
        Check-Run @('-RunLocal','-Directory',$Directory,'-ImageFile',$image) 2 'expected a regular'
    } else { 'SKIPPED: model execution; pass -RunLocal and a verified -Directory separately.' }
} finally {Remove-Item -LiteralPath $fixture -Recurse -Force}
'PASS: pretrained asset plan, byte budgets, opt-in, integrity and failure controls.'
