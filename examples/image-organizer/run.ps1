#Requires -Version 7.5
[CmdletBinding(PositionalBinding=$false)]
param(
    [Parameter(Mandatory,Position=0)][ValidateSet('Import','Search','Duplicates','Edit','Delete','Cancel','Caption')][string]$Action,
    [Parameter(Mandatory)][string]$Library,
    [string]$Folder, [string]$Directory, [switch]$RunLocal, [switch]$ManualOnly,
    [string]$Query, [string]$Id, [string]$Description, [string[]]$Tags, [switch]$ConfirmDelete,
    [string]$ImageFile, [switch]$AllowUserImage
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
function Block($reason) {throw "BLOCKED: $reason"}
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {Block 'Windows x64 required'}
if ($Action -eq 'Caption') {
    if (!$AllowUserImage -or !$ImageFile -or $Id -notmatch '^[a-f0-9]{64}\z') {Block 'Caption requires -AllowUserImage, -ImageFile and a full -Id'}
    if ($ManualOnly -or $RunLocal -or $Folder -or $Directory -or $PSBoundParameters.ContainsKey('Description') -or $PSBoundParameters.ContainsKey('Tags')) {Block 'Caption is separate from import and editing'}
} elseif ($AllowUserImage -or $ImageFile) {Block 'Image opt-in is only for Caption'}
if ($Action -eq 'Import' -and (!$Folder -or ($RunLocal -eq $ManualOnly) -or ($RunLocal -and !$Directory))) {
    Block 'Specify -Folder and either -ManualOnly or -RunLocal -Directory <vision pack>'
}

# Decode from the exact bytes hashed. Flatten transparency onto white and center crop.
function Convert-Image([byte[]]$Bytes) {
    $stream=[IO.MemoryStream]::new($Bytes,$false)
    try {
        $image=[Drawing.Image]::FromStream($stream)
        try {
            if ($image.RawFormat.Guid -notin [Drawing.Imaging.ImageFormat]::Jpeg.Guid,[Drawing.Imaging.ImageFormat]::Png.Guid -or
                [long]$image.Width*$image.Height -gt 24000000) {throw 'Expected PNG/JPEG up to 24 MP'}
            $bitmap=[Drawing.Bitmap]::new(224,224)
            try {
                $g=[Drawing.Graphics]::FromImage($bitmap)
                try {
                    $g.Clear([Drawing.Color]::White)
                    $side=[Math]::Min($image.Width,$image.Height)
                    $crop=[Drawing.Rectangle]::new(($image.Width-$side)/2,($image.Height-$side)/2,$side,$side)
                    $g.DrawImage($image,[Drawing.Rectangle]::new(0,0,224,224),$crop,[Drawing.GraphicsUnit]::Pixel)
                } finally {$g.Dispose()}
                $rgb=[byte[]]::new(224*224*3)
                $i=0
                for ($y=0;$y -lt 224;$y++) {
                    for ($x=0;$x -lt 224;$x++) {
                        $pixel=$bitmap.GetPixel($x,$y)
                        $rgb[$i++]=$pixel.R; $rgb[$i++]=$pixel.G; $rgb[$i++]=$pixel.B
                    }
                }
                return ,$rgb
            } finally {$bitmap.Dispose()}
        } finally {$image.Dispose()}
    } finally {$stream.Dispose()}
}

function Check-Cancel {
    if ([IO.File]::Exists($stopFile)) {throw 'Cancelled. Index unchanged.'}
}

function Read-ImageBytes($file) {
    Assert-LocalRuntimePath $file.FullName
    $inputFile=$file.OpenRead()
    try {
        if ($inputFile.Length -gt 20000000) {Block 'Image exceeds 20 MB'}
        $bytes=[byte[]]::new($inputFile.Length)
        $inputFile.ReadExactly($bytes)
        return ,$bytes
    } finally {$inputFile.Dispose()}
}

function Set-ProvisionalCaption($row) {
    # Never select a path from the catalog on behalf of the caller.
    if ($ImageFile -notmatch '^[a-z]:\\' -or $ImageFile.Substring(2) -match ':|~|[. ](\\|$)' -or
        $ImageFile -notmatch '\.(png|jpe?g)\z' -or $ImageFile -cnotin $row.Paths) {Block 'Specify an exact indexed PNG/JPEG path for this Id'}
    $null=Resolve-AssetRoot ([IO.Path]::GetDirectoryName($ImageFile))
    Assert-LocalRuntimePath $ImageFile
    $file=Get-Item -LiteralPath $ImageFile -Force
    if ($file.PSIsContainer -or $file.LinkType) {Block 'Expected a regular image'}
    $bytes=Read-ImageBytes $file
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -ne $Id) {Block 'Image changed; reimport before captioning'}
    Write-Host 'Preparing one provisional caption...'
    Check-Cancel
    $work=Join-Path (Resolve-AssetRoot "$env:TEMP/windows-local-ai") "caption-$([guid]::NewGuid())"
    $null=New-Item -ItemType Directory -Path $work
    try {
        [IO.File]::WriteAllBytes("$work/selected.rgb",(Convert-Image $bytes))
        Check-Cancel
        & "$PSHOME/pwsh.exe" -NoProfile -NonInteractive -File "$PSScriptRoot/caption-worker.ps1" -AllowUserImage -Work $work -Library $root | Out-Host
        Check-Cancel
        if ($LASTEXITCODE) {throw 'Caption unavailable. Index unchanged.'}
        $proposal="$work/proposal.txt"
        Assert-LocalRuntimePath $proposal
        $text=[IO.File]::ReadAllText($proposal)
        if ([string]::IsNullOrWhiteSpace($text) -or $text.Length -gt 4096 -or $text -match '\p{Cc}') {Block 'Invalid caption'}
        $row | Add-Member -NotePropertyName ProvisionalCaption -NotePropertyValue $text -Force
    } finally {Remove-Item -LiteralPath $work -Recurse -Force}
}

function Import-Batch {
    $source=Resolve-AssetRoot $Folder
    if ($RunLocal) {$pack=Resolve-AssetRoot $Directory}
    $files=@(Get-ChildItem -LiteralPath $source -File | Where-Object Extension -in '.jpeg','.jpg','.png' | Select-Object -First 201)
    if (!$files.Count -or $files.Count -gt 200) {Block 'Select a folder with 1–200 PNG/JPEG files (nonrecursive)'}
    $scratch=Resolve-AssetRoot "$env:TEMP/windows-local-ai"
    $work=Join-Path $scratch "organizer-$([guid]::NewGuid())"
    $null=New-Item -ItemType Directory -Path $work
    try {
        $byHash=@{}
        foreach ($row in $catalog.Images) {$byHash[$row.Id]=$row}
        $number=0
        foreach ($file in $files) {
            Check-Cancel
            $number++
            Write-Host "Reading $number/$($files.Count)"
            $bytes=Read-ImageBytes $file
            $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
            $rgbFile=Join-Path $work "$hash.rgb"
            if (!$byHash.ContainsKey($hash)) {
                $byHash[$hash]=[pscustomobject]@{Id=$hash;Paths=@();Description='';Tags=@();MobileNet=@()}
            }
            $row=$byHash[$hash]
            if (!$row.Paths.Count -or ($RunLocal -and !$row.MobileNet.Count -and ![IO.File]::Exists($rgbFile))) {
                $rgb=Convert-Image $bytes
                if ($RunLocal) {[IO.File]::WriteAllBytes($rgbFile,$rgb)}
            }
            # A path whose bytes changed must not inherit its old annotations.
            foreach ($other in $byHash.Values) {
                if ($other.Id -ne $hash -and $file.FullName -in $other.Paths) {
                    $other.Paths=@($other.Paths -ne $file.FullName)
                }
            }
            if ($file.FullName -notin $row.Paths) {$row.Paths+=@($file.FullName)}
        }
        Check-Cancel
        $pending=@(Get-ChildItem -LiteralPath $work -Filter '*.rgb')
        if ($pending.Count) {
            Write-Host "Classifying $($pending.Count) unique images with MobileNetV2..."
            & "$PSHOME/pwsh.exe" -NoProfile -File "$PSScriptRoot/worker.ps1" -RunLocal -Directory $pack -Work $work -StopFile $stopFile | Out-Host
            Check-Cancel
            if ($LASTEXITCODE) {throw 'Classifier unavailable. Index unchanged.'}
            foreach ($item in $pending) {
                $byHash[$item.BaseName].MobileNet=@([IO.File]::ReadAllText($item.FullName+'.json') | ConvertFrom-Json)
            }
        }
        $catalog.Images=@($byHash.Values | Where-Object {$_.Paths.Count} | Sort-Object Id)
    } finally {Remove-Item -LiteralPath $work -Recurse -Force}
}

$root=Resolve-AssetRoot $Library
if ($Action -eq 'Import') {$null=[IO.Directory]::CreateDirectory($root)}
$index=Join-Path $root 'images.json'
$lockFile=Join-Path $root 'images.lock'
$stopFile=Join-Path $root 'images.cancel'
foreach ($path in $index,$lockFile,$stopFile) {Assert-LocalRuntimePath $path}
if ($Action -eq 'Cancel') {
    if (![IO.File]::Exists($lockFile)) {throw 'No active batch'}
    [IO.File]::Open($stopFile,'CreateNew','Write','None').Dispose()
    return 'Cancellation requested.'
}
if ([IO.File]::Exists($stopFile)) {Block 'Cancellation marker already exists'}
$lease=[IO.File]::Open($lockFile,'CreateNew','ReadWrite','None')
$temp=Join-Path $root "$([guid]::NewGuid()).tmp"
try {
    $catalog=[pscustomobject]@{Version=1;Images=@()}
    if ([IO.File]::Exists($index)) {
        $catalog=[IO.File]::ReadAllText($index) | ConvertFrom-Json -DateKind String
        if ($catalog.Version -ne 1 -or $catalog.Images -isnot [array]) {throw 'Invalid library'}
    } elseif ($Action -ne 'Import') {throw 'Import images first'}
    if ($Action -in 'Search','Duplicates') {
        foreach ($row in $catalog.Images) {
            if ($Action -eq 'Duplicates' -and $row.Paths.Count -lt 2) {continue}
            $fields=@($row.Description)+$row.Tags+$row.MobileNet+$row.Paths
            if ($row.PSObject.Properties['ProvisionalCaption']) {$fields+=$row.ProvisionalCaption}
            if (!$Query -or ($fields -join "`n").Contains($Query,[StringComparison]::OrdinalIgnoreCase)) {$row}
        }
        return
    }
    if ($Action -eq 'Import') {
        Import-Batch
    } else {
        $match=@($catalog.Images | Where-Object Id -eq $Id)
        if ($match.Count -ne 1) {throw 'Select one full Id from Search'}
        if ($Action -eq 'Caption') {
            Set-ProvisionalCaption $match[0]
        } elseif ($Action -eq 'Delete') {
            if (!$ConfirmDelete) {throw 'Use -ConfirmDelete to forget this entry and all its paths'}
            $catalog.Images=@($catalog.Images | Where-Object Id -ne $Id)
        } else {
            if ($PSBoundParameters.ContainsKey('Description')) {$match[0].Description=$Description}
            if ($PSBoundParameters.ContainsKey('Tags')) {$match[0].Tags=@($Tags | ForEach-Object {$_.Trim()} | Where-Object {$_} | Sort-Object -Unique)}
        }
    }
    $json=ConvertTo-Json -InputObject $catalog -Depth 6
    [IO.File]::WriteAllText($temp,$json)
    Check-Cancel
    [IO.File]::Move($temp,$index,$true)
    "Saved $($catalog.Images.Count) unique images."
} finally {
    [IO.File]::Delete($temp)
    [IO.File]::Delete($stopFile)
    $lease.Dispose()
    [IO.File]::Delete($lockFile)
}
