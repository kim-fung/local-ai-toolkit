#Requires -Version 7.0
# Independent process and external working directory per starter. No user input or live endpoint.
param([switch]$WinUI)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot
$cli=Join-Path $repo 'winai.ps1'
$root=Join-Path ([IO.Path]::GetTempPath()) ('windows-local-ai/g-'+[guid]::NewGuid().ToString('N').Substring(0,12))
$null=New-Item -ItemType Directory -Path $root
function Invoke-Checked([string]$File, [string[]]$Tokens) {
    & "$PSHOME/pwsh" -NoProfile -NonInteractive -File $File @Tokens
    if ($LASTEXITCODE) { throw "Starter command failed: $Tokens ($LASTEXITCODE)" }
}
$oldModel,$oldElectron=$env:WINAI_MODEL,$env:WINAI_ELECTRON
try {
    $env:WINAI_MODEL=$env:WINAI_ELECTRON=''
    $cases=@('dotnet vision','dotnet search','electron search')
    if ($WinUI) { $cases+=@('winui knowledge','winui search') }
    foreach ($case in $cases) {
        $framework,$goal=$case.Split(' ')
        $dir=(New-Item -ItemType Directory -Path "$root/$case app").FullName
        Invoke-Checked $cli @('new',$goal,'--framework',$framework,'--destination',$dir,'--apply')
        Invoke-Checked $cli @('validate','--project',$dir)
        $build=@('build','--apply')
        if ($framework -eq 'winui') { $build+=@('--feed',"$repo/examples/winui-local-ai/.local/feed") }
        Push-Location -LiteralPath $dir
        try {
            Invoke-Checked './winai.ps1' $build
            Invoke-Checked './winai.ps1' @('run','--run-local','--smoke')
            if ($framework -eq 'dotnet') {
                if ($goal -eq 'search') { Invoke-Checked './test.ps1' @() }
                $env:WINAI_MODEL='fixture:remote'
                $sample=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File './run.ps1' -RunLocal
                if ($LASTEXITCODE -ne 2 -or !($sample -match 'Sample .*no inference')) { throw 'Live inference failure reported as success' }
                $env:WINAI_MODEL=''
            }
        } finally { Pop-Location }
        foreach ($name in 'LICENSE','NOTICE.md') {
            if ((Get-FileHash -LiteralPath "$dir/$name").Hash -cne (Get-FileHash -LiteralPath "$repo/$name").Hash) { throw "$framework build or smoke did not preserve $name" }
        }
        Invoke-Checked $cli @('validate','--project',$dir)
    }
    "PASS: $($cases.Count) independent external builds and smoke checks; no live model."
} finally {
    $env:WINAI_MODEL,$env:WINAI_ELECTRON=$oldModel,$oldElectron
    Remove-Item -LiteralPath $root -Recurse -Force
}
