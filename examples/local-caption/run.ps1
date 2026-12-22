#Requires -Version 7.0
[CmdletBinding()]param([switch]$Real)
. "$PSScriptRoot/assets.ps1"
$work="$root/run-$([guid]::NewGuid())"
Assert-LocalRuntimePath $work
[void][IO.Directory]::CreateDirectory($work)
try {
    $mode='guards'
    if ($Real) {
        $mode='real'
        Copy-CaptionAssets $work
    }
    Invoke-CachedRuntime -Work $work -Sources "$PSScriptRoot/Caption.cs","$PSScriptRoot/Synthetic.cs" -AppArgs $mode
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
