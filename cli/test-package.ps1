#Requires -Version 7.4
# Packs, installs into a temporary folder only, and runs the installed command from another directory.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
$work = [IO.Directory]::CreateTempSubdirectory('lait-tool-test-').FullName
function Check([int]$Code, [string]$Pattern, [string[]]$Tokens) {
    $text = (& "$work/tool/lait.exe" @Tokens 2>&1) -join "`n"
    if ($LASTEXITCODE -ne $Code -or $text -notmatch $Pattern) { throw "Unexpected exit $LASTEXITCODE for $Tokens`: $text" }
}
Push-Location $work
try {
    & "$PSScriptRoot/package.ps1" -Destination "$work/feed"
    $version = ([xml](Get-Content -Raw "$PSScriptRoot/lait.csproj")).SelectSingleNode('//Version').InnerText
    Set-Content nuget.config '<configuration><packageSources><clear/><add key="local" value="feed"/></packageSources></configuration>'
    dotnet tool install LocalAIToolkit --version $version --tool-path "$work/tool" --configfile nuget.config
    if ($LASTEXITCODE) { throw 'Install failed.' }
    Set-Content lait.ps1 'exit 91'
    Check 0 "^lait $([regex]::Escape($version))$" @('--version')
    Check 0 'notice 2' @('demo','--run-local')
    Check 0 'Created foundry summarize' @('new','summarize','--destination',"$work/app",'--apply')
    Check 0 'Matched foundry summarize' @('validate','--project',"$work/app")
    Check 0 'Created dotnet search' @('new','search','--framework','dotnet','--destination',"$work/search",'--apply')
    Check 0 'minilm' @('models','list')
    Check 2 'USAGE' @('new','nothing')
    'PASS: packed, installed into a temporary folder and ran 7 commands. Nothing published.'
} finally {
    Pop-Location
    Remove-Item -LiteralPath $work -Recurse -Force
}