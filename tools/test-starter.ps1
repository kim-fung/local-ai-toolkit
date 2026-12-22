#Requires -Version 7.0
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path $PSScriptRoot
$scratch=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/starter test $([guid]::NewGuid().ToString('N'))"
$cli="$repo/lait.ps1"
$version=(Get-Content -Raw -LiteralPath "$repo/plugins/windows-local-ai/plugin.json" | ConvertFrom-Json).version
$versionPattern=[regex]::Escape($version)+'$'
$count=0
function Check($expected,$pattern,[string[]]$tokens) {
    $result=& "$PSHOME/pwsh" -NoProfile -NonInteractive -File $cli @tokens 2>&1
    if ($LASTEXITCODE -ne $expected -or ($result -join "`n") -notmatch $pattern) { throw "Unexpected $LASTEXITCODE for $tokens : $result" }
    $script:count++
}
$null=New-Item -ItemType Directory -Path $scratch
try {
    $project=Join-Path $scratch 'existing [app]'
    $null=New-Item -ItemType Directory -Path $project
    Check 0 "^lait $versionPattern" @('--version')
    Check 0 'CAPABILITY' @('new','--help')
    Check 0 'No installation' @('setup')
    Check 0 'cannot prove placement' @('devices')
    Check 0 'Ollama' @('explain','--goal','chat','--provider','Ollama')
    Check 0 'no project inspection' @('init','--host-name','OpenCode')
    Check 0 'No visible root' @('analyze','--project',$project,'--inspect-markers')
    Check 0 'Dry run' @('new','knowledge','--destination',$project,'--framework','winui')
    Check 0 'Dry run' @('add','chat','--project',$project)
    Check 0 'Dry run' @('build','--project',$project)
    Check 0 'Dry run' @('run','--project',$project,'--smoke')
    foreach ($bad in @(
        @('new','--apply'),@('new','bad','--apply'),@('new','chat','--framework','other'),
        @('new','chat','--destination',$project,'--ap'),@('new','chat','--a-pply'),
        @('new','chat','--apply','-Apply'),@('new','chat','--apply','--help'),
        @('run','--project',$project,'--run'),@('run','--project',$project,'--run-local','-RunLocal'),
        @('validate','--project',$project,'--apply'),@('devices','--insp'),@('setup','--apply'),
        @('add','--project',$project,'--apply'),@('export','--destination',"$scratch/a.ps1",'--apply')
    )) { Check 2 'USAGE' $bad }
    if ((Get-ChildItem -LiteralPath $scratch -Force).Count -ne 1 -or (Get-ChildItem -LiteralPath $project -Force)) { throw 'Preview mutated a directory' }
    $report="$scratch/review.json"
    Check 0 'Dry run' @('export','--destination',$report)
    Check 0 'blank report' @('export','--destination',$report,'--apply')
    Check 1 'FAILED' @('export','--destination',$report,'--apply')
    $json=Get-Content -Raw -LiteralPath $report | ConvertFrom-Json
    if ($json.shareApproved -ne $false -or $json.observations.Count -or $json.status -ne 'unverified') { throw 'Invalid report' }
    Check 1 'traversal' @('new','chat','--destination',"$scratch/../unsafe",'--apply')
    Check 1 'outside this checkout' @('new','chat','--destination',"$repo/example-bad",'--apply')
    if ($IsWindows) {
        $link=New-Item -ItemType Junction -Path "$scratch/link" -Target $project
        Check 1 'Linked project' @('new','chat','--destination',"$scratch/link/new",'--apply')
        $link.Delete()
    }
    foreach ($framework in 'winui','dotnet','electron') {
        $folder=if ($framework -eq 'winui') { $project } else { "$scratch/$framework" }
        $create=@('new','chat','--framework',$framework,'--destination',$folder,'--apply')
        Check 0 'Created' $create
        Check 1 'new or empty' $create
        Check 0 "Matched $framework chat" @('validate','--project',$folder)
        $marker=Get-Content -Raw -LiteralPath "$folder/winai-project.json" | ConvertFrom-Json
        if ($marker.generatorVersion -cne $version) { throw "Incorrect $framework generator version" }
        foreach ($name in 'lait.ps1','winai.ps1') {
            $cli="$folder/$name"
            Check 0 "^lait starter $versionPattern" @('--version')
            Check 0 '\./lait build' @('--help')
            Check 0 'Dry run' @('run')
            Check 2 'Invalid' @('run','--apply')
            if ($framework -ne 'winui') { Check 2 'Only WinUI' @('build','--feed',$scratch) }
            else { Check 2 'requires --feed' @('build','--apply') }
        }
        $cli="$repo/lait.ps1"
        if ($framework -eq 'dotnet') {
            foreach ($name in 'lait.ps1','winai.ps1') {
                Add-Content -LiteralPath "$folder/$name" -Value '# changed launcher'
                Check 1 "Starter changed: $name" @('validate','--project',$folder)
                Remove-Item -LiteralPath "$folder/$name"
                Check 1 "Starter changed: $name \(missing\)" @('validate','--project',$folder)
                [IO.File]::Copy("$repo/tools/project-entry.ps1","$folder/$name")
            }
            # Exercise the documented extensionless commands with a harmless failing child.
            Set-Content -LiteralPath "$folder/test.ps1" -Value "'fixture test'; exit 37"
            Push-Location -LiteralPath $folder
            try {
                foreach ($entry in './lait','./winai') {
                    $result=& $entry test --apply
                    if ($LASTEXITCODE -ne 37 -or $result -cne 'fixture test') { throw "Lost child exit code: $entry" }
                }
            } finally { Pop-Location }
            [IO.File]::Copy("$repo/templates/dotnet/test.ps1","$folder/test.ps1",$true)
        }
        foreach ($name in 'LICENSE','NOTICE.md') {
            if ((Get-FileHash -LiteralPath "$folder/$name").Hash -cne (Get-FileHash -LiteralPath "$repo/$name").Hash) { throw "Incorrect $framework $name" }
            Add-Content -LiteralPath "$folder/$name" -Value 'changed'
            Check 1 "Starter changed: $name" @('validate','--project',$folder)
            [IO.File]::Copy("$repo/$name","$folder/$name",$true)
        }
        Add-Content -LiteralPath "$folder/run.ps1" -Value '# user customization'
        Check 1 'Starter changed' @('run','--project',$folder,'--run-local')
    }
    $before=(Get-FileHash -LiteralPath "$project/run.ps1").Hash
    Check 0 'Created' @('add','search','--framework','dotnet','--project',$project,'--apply')
    if (Test-Path -LiteralPath "$project/winai-search") { throw 'Add wrote sources in the existing project tree' }
    Check 0 'Matched dotnet search' @('validate','--project',"$project-winai-search")
    if ((Get-FileHash -LiteralPath "$project/run.ps1").Hash -ne $before) { throw 'Add modified the original' }
    $legacy="$project-winai-search"
    $markerPath="$legacy/winai-project.json"
    $marker=Get-Content -Raw -LiteralPath $markerPath | ConvertFrom-Json
    # Reconstruct the pre-rename launcher (8eee88f), not a new launcher with an old version stamp.
    $previous=[IO.File]::ReadAllText("$legacy/winai.ps1").Replace('./lait','./winai').Replace("'lait starter ","'winai starter ").Replace($version,'1.0.0-beta.1')
    [IO.File]::WriteAllText("$legacy/winai.ps1",$previous)
    Remove-Item -LiteralPath "$legacy/lait.ps1"
    $hash='230DFA2F3C255F7080B61C5215A61CA51496B00ACD7A5B67691E1834B14992B1'
    if ((Get-FileHash -LiteralPath "$legacy/winai.ps1").Hash -cne $hash) { throw 'Incorrect 8eee88f fixture' }
    $drift=if ($version -eq '1.0.0-beta.1') { 'launcher drift: pre-rename.*both report 1\.0\.0-beta\.1' } else { 'version drift: launcher 1\.0\.0-beta\.1' }
    foreach ($tokens in @(@('validate','--project',$legacy),@('build','--project',$legacy,'--apply'),@('run','--project',$legacy,'--run-local','--smoke'))) {
        Check 1 "$drift.*lait.ps1 \(missing\).*winai.ps1.*new folder" $tokens
    }
    if ((Test-Path -LiteralPath "$legacy/lait.ps1") -or (Get-FileHash -LiteralPath "$legacy/winai.ps1").Hash -cne $hash) { throw 'Older starter was migrated' }
    [IO.File]::Copy("$repo/tools/project-entry.ps1","$legacy/lait.ps1")
    [IO.File]::Copy("$repo/tools/project-entry.ps1","$legacy/winai.ps1",$true)
    $old='0.59.0-preview.1'
    $marker.generatorVersion=$old
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    Check 1 'mismatched generatorVersion' @('validate','--project',$legacy)
    $marker.PSObject.Properties.Remove('generatorVersion')
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    Check 1 'Missing.*generatorVersion' @('validate','--project',$legacy)
    $launcher=$previous.Replace('1.0.0-beta.1',$old)
    [IO.File]::WriteAllText("$legacy/winai.ps1",$launcher)
    Check 1 'version drift: launcher 0\.59.*new folder' @('validate','--project',$legacy)
    [IO.File]::WriteAllText("$legacy/winai.ps1",$launcher.Replace($old,'0.69.0-preview.1'))
    Check 1 'version drift: launcher 0\.69.*new folder' @('validate','--project',$legacy)
    [IO.File]::WriteAllText("$legacy/winai.ps1",$launcher.Replace($old,'0.79.0-preview.1'))
    Check 1 'version drift: launcher 0\.79.*new folder' @('validate','--project',$legacy)
    [IO.File]::WriteAllText("$legacy/winai.ps1",$launcher.Replace($old,'0.89.0-preview.1'))
    Check 1 'version drift: launcher 0\.89.*new folder' @('validate','--project',$legacy)
    [IO.File]::WriteAllText("$legacy/winai.ps1",$launcher.Replace($old,'0.99.0-preview.1'))
    Check 1 'version drift: launcher 0\.99.*new folder' @('validate','--project',$legacy)
    Add-Content -LiteralPath "$legacy/Program.cs" -Value '// different template'
    foreach ($action in 'build','run') {
        $grant=if ($action -eq 'build') { '--apply' } else { '--run-local' }
        Check 1 'version drift.*Program.cs.*winai.ps1' @($action,'--project',$legacy,$grant)
    }
    [IO.File]::Copy("$repo/templates/dotnet/Program.cs","$legacy/Program.cs",$true)
    $marker | Add-Member -NotePropertyName generatorVersion -NotePropertyValue $version
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    Check 1 'version drift' @('validate','--project',$legacy)
    Add-Content -LiteralPath "$legacy/winai.ps1" -Value '# same version text, different launcher'
    Check 1 'Starter changed: winai.ps1' @('validate','--project',$legacy)
    [IO.File]::Copy("$repo/tools/project-entry.ps1","$legacy/winai.ps1",$true)
    Remove-Item -LiteralPath "$legacy/LICENSE"
    Check 1 'LICENSE' @('validate','--project',$legacy)
    "PASS: $count starter checks. No build or app execution."
} finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
