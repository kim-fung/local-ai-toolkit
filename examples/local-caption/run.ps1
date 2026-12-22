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
        foreach ($name in $files.Keys) {
            CheckFile "$root/$name" $files[$name]
            [IO.File]::Copy("$root/$name","$work/$name",$false)
            CheckFile "$work/$name" $files[$name]
        }
    }
    Invoke-CachedRuntime -Work $work -Sources "$PSScriptRoot/Caption.cs" -AppArgs $mode
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
