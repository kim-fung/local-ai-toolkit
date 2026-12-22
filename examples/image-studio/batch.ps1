#Requires -Version 7.5
param([ValidateSet('Manual','Classify','Caption','Export')][string]$Action,[guid]$Session)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../pretrained/assets.ps1"
. "$PSScriptRoot/../ort-runtime.ps1"
function Block($reason) { throw $reason }
$lib=Resolve-AssetRoot "$env:TEMP/windows-local-ai/studio-$Session"
$organizer="$PSScriptRoot/../image-organizer/run.ps1"
$request=[Console]::In.ReadToEnd() | ConvertFrom-Json -DateKind String
function Check-Stop {
    if ([IO.File]::Exists("$lib/stop")) {throw 'Cancelled'}
}
function Local-Folder([string]$path) {
    if ($path -notmatch '^[a-z]:\\' -or $path.Substring(2) -match ':|~|[. ](\\|$)') {throw 'Local folder required'}
    $dir=Resolve-AssetRoot $path
    Assert-LocalRuntimePath $dir
    if (![IO.Directory]::Exists($dir)) {throw 'Missing folder'}
    $dir
}
function Read-Verified($path,$id) {
    Assert-LocalRuntimePath $path
    $stream=[IO.File]::OpenRead($path)
    try {
        if ($stream.Length -gt 20000000) {throw 'Source changed'}
        $bytes=[byte[]]::new($stream.Length)
        $stream.ReadExactly($bytes)
        if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -cne $id) {throw 'Source changed'}
        return ,$bytes
    } finally {$stream.Dispose()}
}
Check-Stop
if ($Action -eq 'Caption') {
    & $organizer Caption -Library $lib -Id $request.Id -ImageFile $request.Path -AllowUserImage
} elseif ($Action -eq 'Export') {
    try {$dir=Local-Folder $request.Folder} catch {exit 13}
    # Never stream partially collected records to stdout on an early error exit.
    $items=[Collections.Generic.List[object]]::new()
    foreach ($row in (& $organizer Search -Library $lib)) {
        $review=$request.Reviews | Where-Object Id -CEQ $row.Id
        if (!$review) {continue}
        if (![string]::IsNullOrWhiteSpace($review.Alt)) {
            foreach ($path in $row.Paths) {
                Check-Stop
                try {$null=Read-Verified $path $row.Id}
                catch {
                    [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
                    [Console]::Out.WriteLine([IO.Path]::GetFileName($path))
                    if ($_.Exception.Message -eq 'Source changed') {exit 10}
                    $cause=$_.Exception.GetBaseException()
                    if ($cause -is [IO.FileNotFoundException] -or $cause -is [IO.DirectoryNotFoundException]) {exit 11}
                    exit 12
                }
                $items.Add([ordered]@{file=[IO.Path]::GetFileName($path); sha256=$row.Id; alt=$review.Alt; tags=$review.Tags})
            }
        }
    }
    if (!$items.Count) {throw 'Nothing reviewed'}
    $json=ConvertTo-Json -InputObject $items.ToArray() -Depth 4
    $tmp=Join-Path $dir "studio-$Session.tmp"
    $out=Join-Path $dir 'alt-text.json'
    try {
        $file=[IO.File]::Open($tmp,'CreateNew','Write','None')
        try {
            try {$file.Write([Text.Encoding]::UTF8.GetBytes($json))} finally {$file.Dispose()}
            Check-Stop
            [IO.File]::Move($tmp,$out,$false)
        } finally {[IO.File]::Delete($tmp)}
    } catch {
        if ([IO.File]::Exists($out)) {exit 14}
        exit 13
    }
} else {
    $source=Local-Folder $request.Folder
    $options=if ($Action -eq 'Classify') {@{RunLocal=$true;Directory="$env:TEMP/windows-local-ai/models"}} else {@{ManualOnly=$true}}
    & $organizer Import -Folder $source -Library $lib @options
    foreach ($row in (& $organizer Search -Library $lib)) {
        Check-Stop
        $stream=[IO.MemoryStream]::new((Read-Verified $row.Paths[0] $row.Id),$false)
        try {
            $image=[Drawing.Image]::FromStream($stream)
            try {
                $scale=[Math]::Min(1.0,900.0/[Math]::Max($image.Width,$image.Height))
                $preview=[Drawing.Bitmap]::new($image,[Math]::Max(1,[int]($image.Width*$scale)),[Math]::Max(1,[int]($image.Height*$scale)))
                try {$preview.Save("$lib/$($row.Id).png",[Drawing.Imaging.ImageFormat]::Png)} finally {$preview.Dispose()}
            } finally {$image.Dispose()}
        } finally {$stream.Dispose()}
    }
}
