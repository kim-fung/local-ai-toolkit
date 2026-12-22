#Requires -Version 7.5
param([switch]$RunLocal,[string]$Directory)
$ErrorActionPreference='Stop'
if ($RunLocal -and !$Directory) {throw 'Supply -Directory for live tests'}
. "$PSScriptRoot/../pretrained/assets.ps1"
$root=Resolve-AssetRoot "$env:TEMP/windows-local-ai/test-organizer-$([guid]::NewGuid())"
$folder=Join-Path $root 'drawings'
$lib=Join-Path $root 'library'
$app="$PSScriptRoot/run.ps1"
function Reject([scriptblock]$Call,[string]$Expected) {
    try {& $Call} catch {if ($_.Exception.Message.Contains($Expected)) {return}; throw}
    throw "Expected failure: $Expected"
}
$null=[IO.Directory]::CreateDirectory($folder)
try {
    $png=Join-Path $folder 'dial.png'
    $bitmap=[Drawing.Bitmap]::new(224,224)
    $g=[Drawing.Graphics]::FromImage($bitmap)
    try {
        $g.Clear([Drawing.Color]::LightGray)
        $g.FillEllipse([Drawing.Brushes]::Black,11,11,202,202)
        $g.FillEllipse([Drawing.Brushes]::Ivory,20,20,184,184)
        $pen=[Drawing.Pen]::new([Drawing.Color]::Black,5)
        try {
            for ($i=0;$i -lt 12;$i++) {
                $g.TranslateTransform(112,112); $g.RotateTransform(30*$i)
                $g.DrawLine($pen,0,77,0,91); $g.ResetTransform()
            }
            $g.DrawLine($pen,69,90,112,112); $g.DrawLine($pen,112,112,175,81)
        } finally {$pen.Dispose()}
        $bitmap.Save($png,[Drawing.Imaging.ImageFormat]::Png)
        $g.Clear([Drawing.Color]::Green)
        $bitmap.Save("$folder/green.jpg",[Drawing.Imaging.ImageFormat]::Jpeg)
    } finally {$g.Dispose();$bitmap.Dispose()}
    Copy-Item $png "$folder/copy.png"
    Reject {& $app Import -Folder $folder -Library $lib} 'BLOCKED'
    & $app Import -Folder $folder -Library $lib -ManualOnly
    $dial=& $app Duplicates -Library $lib
    if (@(& $app Search -Library $lib).Count -ne 2 -or $dial.Paths.Count -ne 2 -or $dial.MobileNet.Count) {throw 'Manual index'}
    & $app Edit -Library $lib -Id $dial.Id -Description 'Lunch break' -Tags ' Work ','work','Monday'
    & $app Import -Folder $folder -Library $lib -ManualOnly
    $hit=& $app Search -Library $lib -Query 'BREAK'
    if ($hit.Tags.Count -ne 2 -or (& $app Search -Library $lib -Query Monday).Id -ne $dial.Id) {throw 'Annotation search'}
    $before=Get-FileHash "$lib/images.json"
    [IO.File]::WriteAllText("$folder/bad.png",'invalid')
    Reject {& $app Import -Library $lib -Folder $folder -ManualOnly} 'FromStream'
    Remove-Item "$folder/bad.png"
    Reject {
        & $app Import -Library $lib -Folder $folder -ManualOnly 6>&1 | ForEach-Object {
            if ("$_" -eq 'Reading 1/3') {& $app Cancel -Library $lib}
        }
    } 'Cancelled'
    Reject {& $app Delete -Library $lib -Id $dial.Id} 'ConfirmDelete'
    if ((Get-FileHash "$lib/images.json").Hash -ne $before.Hash) {throw 'Partial write'}
    if ($RunLocal) {
        & $app Import -Library $lib -Folder $folder -RunLocal -Directory $Directory
        $hit=& $app Search -Library $lib -Query 'clock'
        if ($hit.Id -ne $dial.Id -or $hit.MobileNet.Count -ne 5 -or $hit.Description -ne 'Lunch break') {throw 'Expected clock in top five'}
        "Live MobileNetV2: $($hit.MobileNet -join '; ')"
    }
    & $app Delete -Library $lib -Id $dial.Id -ConfirmDelete
    if ((& $app Search -Library $lib -Query 'dial.png') -or (Get-FileHash $png).Hash -ne $dial.Id) {throw 'Forget entry only'}
    'PASS: synthetic images, indexing, annotations, rollback and deletion'
} finally {Remove-Item -LiteralPath $root -Recurse -Force}
