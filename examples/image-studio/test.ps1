#Requires -Version 7.5
param([switch]$RunLocal)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../pretrained/assets.ps1"
$id=[guid]::NewGuid()
$root=Resolve-AssetRoot "$env:TEMP/local-ai-toolkit/studio-test-$id"
$dir="$PSScriptRoot/bin/Release/net11.0-windows10.0.26100.0"
$folder=Join-Path $root 'drawings'
$null=New-Item -ItemType Directory -Path $root
try {
    $null=New-Item -ItemType Directory -Path $folder
    # Same synthetic clock as image-organizer/test.ps1.
    $bitmap=[Drawing.Bitmap]::new(224,224)
    $g=[Drawing.Graphics]::FromImage($bitmap)
    $pen=[Drawing.Pen]::new([Drawing.Color]::Black,5)
    try {
        $g.Clear([Drawing.Color]::LightGray)
        $g.FillEllipse([Drawing.Brushes]::Black,11,11,202,202)
        $g.FillEllipse([Drawing.Brushes]::Ivory,20,20,184,184)
        for ($i=0;$i -lt 12;$i++) {
            $g.TranslateTransform(112,112); $g.RotateTransform(30*$i)
            $g.DrawLine($pen,0,77,0,91); $g.ResetTransform()
        }
        $g.DrawLine($pen,69,90,112,112); $g.DrawLine($pen,112,112,175,81)
        $bitmap.Save("$folder/dial.png",[Drawing.Imaging.ImageFormat]::Png)
        $g.Clear([Drawing.Color]::Green)
        $bitmap.Save("$folder/green.jpg",[Drawing.Imaging.ImageFormat]::Jpeg)
    } finally {$pen.Dispose();$g.Dispose();$bitmap.Dispose()}
    Copy-Item -LiteralPath "$folder/dial.png" -Destination "$folder/copy.png"
    $arguments=@('--smoke',"$id")
    if ($RunLocal) {$arguments+='--local'}
    $start=[datetime]::UtcNow
    $process=Start-Process "$dir/Studio.exe" -ArgumentList $arguments -PassThru
    if (!$process.WaitForExit(120000)) {throw 'UI smoke exceeded deadline. Check the running window.'}
    if ($process.ExitCode -ne 0) {throw "UI smoke failed ($($process.ExitCode)). Check failure.txt in the build folder."}
    foreach ($name in 'studio.png','narrow.png','close.png') {
        if ((Get-Item -LiteralPath "$dir/$name").LastWriteTimeUtc -lt $start) {throw 'Stale capture'}
    }
    $rows=Get-Content -LiteralPath "$root/alt-text.json" -Raw | ConvertFrom-Json
    if ($rows.Count -ne 2 -or (($rows.file | Sort-Object) -join ',') -ne 'copy.png,dial.png') {throw 'Review scope'}
    foreach ($row in $rows) {
        if (($row.PSObject.Properties.Name -join ',') -ne 'file,sha256,alt,tags' -or
            $row.sha256 -ne (Get-FileHash -LiteralPath "$folder/copy.png").Hash -or
            $row.alt -cne 'An ivory clock with black hands pointing to ten and two.' -or
            ($row.tags -join ',') -cne 'clock,workshop') {throw 'Unexpected export'}
    }
    # Check stale duplicate protection independently of the UI. Change only a test-generated copy.
    $library=Resolve-AssetRoot "$env:TEMP/local-ai-toolkit/studio-$id"
    $null=New-Item -ItemType Directory -Path $library
    try {
        $null=& "$PSScriptRoot/../image-organizer/run.ps1" Import -Library $library -Folder $folder -ManualOnly
        Copy-Item -LiteralPath "$folder/green.jpg" -Destination "$folder/dial.png" -Force
        $payload=@{Folder=$folder;Reviews=@(@{Id=$rows[0].sha256;Alt='clock';Tags=@()})} | ConvertTo-Json -Depth 5 -Compress
        $reason=$payload | & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File "$PSScriptRoot/batch.ps1" Export $id 2>&1 | Out-String
        if ($LASTEXITCODE -ne 10 -or $reason.Trim() -cne 'dial.png' -or (Test-Path -LiteralPath "$folder/alt-text.json")) {throw 'Changed source was not identified'}
        Remove-Item -LiteralPath "$folder/dial.png"
        $reason=$payload | & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File "$PSScriptRoot/batch.ps1" Export $id 2>&1 | Out-String
        if ($LASTEXITCODE -ne 11 -or $reason.Trim() -cne 'dial.png') {throw 'Missing source was not identified'}
    } finally {Remove-Item -LiteralPath $library -Recurse -Force}
    "PASS: import, preview, copies, search, correction, review, close protection, failed marker, hung worker tree termination, retry, export, destination errors, changed and missing file names. MobileNet + ViT-GPT2: $RunLocal"
} finally {Remove-Item -LiteralPath $root -Recurse -Force}
