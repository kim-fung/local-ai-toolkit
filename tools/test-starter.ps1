#Requires -Version 7.0
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path $PSScriptRoot
$scratch=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/starter test $([guid]::NewGuid().ToString('N'))"
$cli="$repo/lait.ps1"
$version=(Get-Content -Raw -LiteralPath "$repo/plugins/local-ai-toolkit/plugin.json" | ConvertFrom-Json).version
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
    Check 0 'Dry run: create foundry summarize' @('new','summarize')
    Check 2 'USAGE' @('new','summarize','--framework','dotnet')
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
    foreach ($framework in 'winui','dotnet','electron','foundry','server') {
        $folder=if ($framework -eq 'winui') { $project } else { "$scratch/$framework" }
        $goal=if ($framework -eq 'server') { 'summarize' } else { 'chat' }
        $create=@('new',$goal,'--framework',$framework,'--destination',$folder,'--apply')
        Check 0 'Created' $create
        Check 1 'new or empty' $create
        Check 0 "Matched $framework $goal" @('validate','--project',$folder)
        $marker=Get-Content -Raw -LiteralPath "$folder/lait-project.json" | ConvertFrom-Json
        if ($marker.format -cne 'lait-1' -or $marker.generatorVersion -cne $version) { throw "Incorrect $framework starter marker" }
        $cli="$folder/lait.ps1"
        Check 0 "^lait starter $versionPattern" @('--version')
        Check 0 '\./lait build' @('--help')
        Check 0 'Dry run' @('run')
        Check 2 'Invalid' @('run','--apply')
        if ($framework -eq 'foundry') { Check 0 'Dry run' @('build','--feed',$scratch) }
        elseif ($framework -ne 'winui') { Check 2 'Only WinUI' @('build','--feed',$scratch) }
        else { Check 2 'requires --feed' @('build','--apply') }
        $cli="$repo/lait.ps1"
        if ($framework -eq 'dotnet') {
            Add-Content -LiteralPath "$folder/lait.ps1" -Value '# changed launcher'
            Check 1 'Starter changed: lait.ps1' @('validate','--project',$folder)
            Remove-Item -LiteralPath "$folder/lait.ps1"
            Check 1 'Starter changed: lait.ps1 \(missing\)' @('validate','--project',$folder)
            [IO.File]::Copy("$repo/tools/project-entry.ps1","$folder/lait.ps1")
            # Exercise the documented extensionless command with a harmless failing child.
            Set-Content -LiteralPath "$folder/test.ps1" -Value "'fixture test'; exit 37"
            Push-Location -LiteralPath $folder
            try {
                $result=./lait test --apply
                if ($LASTEXITCODE -ne 37 -or $result -cne 'fixture test') { throw 'Lost child exit code: ./lait' }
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
        Check 1 'Starter changed: run.ps1.*You can keep edits' @('validate','--project',$folder)
        # Edits do not stop a run. This one ends before anything starts.
        Set-Content -LiteralPath "$folder/run.ps1" -Value "'edited run'"
        Check 0 'edited run' @('run','--project',$folder,'--run-local')
        if ($framework -in 'foundry','server') {
            Copy-Item -LiteralPath "$repo/templates/$framework/run.ps1" -Destination "$folder/run.ps1"
            Set-Content -LiteralPath "$folder/model.json" -Value '{"model":"mine"}'
            Check 0 "Matched $framework" @('validate','--project',$folder)
        }
    }
    $before=(Get-FileHash -LiteralPath "$project/run.ps1").Hash
    Check 0 'Created' @('add','search','--framework','dotnet','--project',$project,'--apply')
    if (Test-Path -LiteralPath "$project/lait-search") { throw 'Add wrote sources in the existing project tree' }
    Check 0 'Matched dotnet search' @('validate','--project',"$project-lait-search")
    if ((Get-FileHash -LiteralPath "$project/run.ps1").Hash -ne $before) { throw 'Add modified the original' }
    $legacy="$project-lait-search"
    $markerPath="$legacy/lait-project.json"
    $marker=Get-Content -Raw -LiteralPath $markerPath | ConvertFrom-Json
    Move-Item -LiteralPath $markerPath -Destination "$legacy/previous-project.json"
    $commands=@(@('validate','--project',$legacy),@('build','--project',$legacy,'--apply'),@('run','--project',$legacy,'--run-local','--smoke'))
    foreach ($tokens in $commands) { Check 1 'Missing or invalid lait-project.json.*new folder' $tokens }
    if (Test-Path -LiteralPath $markerPath) { throw 'Prior starter was migrated' }
    $marker.format='previous-1'
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    foreach ($tokens in $commands) { Check 1 'Unknown starter type' $tokens }
    $cli="$legacy/lait.ps1"
    Check 1 'Unknown starter type' @('test','--apply')
    $cli="$repo/lait.ps1"
    $marker.format='lait-1'
    $old='0.59.0-preview.1'
    $marker.generatorVersion=$old
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    Check 1 'mismatched generatorVersion' @('validate','--project',$legacy)
    $marker.PSObject.Properties.Remove('generatorVersion')
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    Check 1 'Missing.*generatorVersion' @('validate','--project',$legacy)
    $marker | Add-Member -NotePropertyName generatorVersion -NotePropertyValue $version
    $marker | ConvertTo-Json | Set-Content -LiteralPath $markerPath
    Add-Content -LiteralPath "$legacy/Program.cs" -Value '// different template'
    Add-Content -LiteralPath "$legacy/lait.ps1" -Value '# same version text, different launcher'
    Check 1 'Starter changed: Program.cs.*lait.ps1' @('validate','--project',$legacy)
    [IO.File]::Copy("$repo/templates/dotnet/Program.cs","$legacy/Program.cs",$true)
    Check 1 'Starter changed: lait.ps1' @('validate','--project',$legacy)
    [IO.File]::Copy("$repo/tools/project-entry.ps1","$legacy/lait.ps1",$true)
    Remove-Item -LiteralPath "$legacy/LICENSE"
    Check 1 'LICENSE' @('validate','--project',$legacy)
    "PASS: $count starter checks. No build or app execution."
} finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
