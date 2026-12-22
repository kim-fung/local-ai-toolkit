#Requires -Version 7.4
[CmdletBinding()]
param([switch]$LocalOnly, [string]$Name = 'beta')

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
if (!$LocalOnly) { throw 'Review the trusted checkout and specify -LocalOnly to create a private source ZIP. Publication blocked.' }
if ($Name -cnotmatch '\A[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}\z') { throw 'Use a simple local rehearsal name, not a path.' }
Write-Warning 'Local-only beta rehearsal. Publication blocked. Do not upload, distribute or add to release packages.'
$repo = Split-Path $PSScriptRoot
$temp = [IO.Path]::GetTempPath()
if (!$IsWindows -or $temp -notmatch '^[A-Za-z]:[\\/]' -or [IO.DriveInfo]::new($temp).DriveType -ne 'Fixed') {
    throw 'Use a private local Windows temporary folder on a fixed drive.'
}
$destination = Join-Path $temp "winai-source-$Name.zip"
if (Test-Path -LiteralPath $destination) { throw 'Destination already exists. Choose another -Name.' }

function Read-GitSource {
    $lines = @(git --no-optional-locks --no-lazy-fetch -C $repo -c core.autocrlf=false -c core.quotePath=false @args 2>&1)
    if ($LASTEXITCODE -or ($lines | Where-Object { $_ -is [Management.Automation.ErrorRecord] })) {
        throw 'Git source verification failed. Use a complete trusted local checkout and commit intended inputs.'
    }
    $lines
}
function Assert-CleanSource {
    if ((Read-GitSource status --porcelain=v1 --untracked-files=all --ignore-submodules=none) -or
        (Read-GitSource ls-files -v | Where-Object { $_ -cnotmatch '^H ' })) {
        throw 'Dirty or incomplete source. Review staged, unstaged and untracked files and index flags.'
    }
}

Assert-CleanSource
& "$PSScriptRoot/check-source-tree.ps1" | Out-Null
$tree = Read-GitSource rev-parse --verify 'HEAD^{tree}'
$files = @(Read-GitSource ls-files --cached)
if (!$files.Count -or ($files -match '(^|/)\.git(/|$)|^"|^(\.private|\.planning)/') -or
    (Read-GitSource ls-files --stage | Where-Object { $_ -notmatch '^100(644|755) ' })) {
    throw 'Expected ordinary indexed source files only.'
}
. "$PSScriptRoot/collection.ps1"
$work = [IO.Directory]::CreateTempSubdirectory('winai-source-').FullName
try {
    $archive = Join-Path $work 'source.zip'
    $snapshot = Join-Path $work 'snapshot'
    # A tree, not a commit: no commit ID in the ZIP comment. Match package-all's clock.
    Read-GitSource archive --format=zip --mtime=2000-01-01T00:00:00Z -o $archive $tree
    Expand-Archive -LiteralPath $archive -DestinationPath $snapshot
    Assert-Payload $snapshot $files
    foreach ($file in $files) {
        $inputFile = Get-Item -LiteralPath (Join-Path $repo $file) -Force
        if (($inputFile.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            (Get-FileHash -LiteralPath $inputFile.FullName).Hash -cne (Get-FileHash -LiteralPath (Join-Path $snapshot $file)).Hash) {
            throw 'Archive bytes differ from checkout. Check Git attributes and local edits.'
        }
    }
    Assert-Collection $snapshot
    Assert-CleanSource
    if ($tree -cne (Read-GitSource rev-parse --verify 'HEAD^{tree}')) { throw 'HEAD changed during rehearsal.' }
    $hash = (Get-FileHash -LiteralPath $archive).Hash
    [IO.File]::Move($archive,$destination)
    [pscustomobject]@{ Path=$destination; SHA256=$hash; Files=$files.Count; Publication='blocked' }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
