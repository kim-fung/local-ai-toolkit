#Requires -Version 7.4
# Lists models other apps saved on this PC. Read-only. Run in its own process, because it compiles a type.
param([ValidateSet('installed','use')][string]$Action='installed',[string]$Id,[string]$Directory,[string]$Destination,
    [switch]$Apply,[switch]$Inspect,[switch]$Duplicates,[switch]$ShowPaths,[switch]$Json)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$command="models $Action"

function Write-Report($Report,[string[]]$Lines,[int]$Code) {
    if ($Json) { $Report | ConvertTo-Json -Depth 6 -Compress } elseif ($Code) { [Console]::Error.WriteLine($Lines -join "`n") } else { $Lines }
    exit $Code
}
function Format-Size([long]$Bytes) {
    if ($Bytes -ge 1GB) { '{0:0.0} GB' -f ($Bytes/1GB) } elseif ($Bytes -ge 1MB) { '{0:0} MB' -f ($Bytes/1MB) } else { '{0:0} KB' -f [Math]::Ceiling($Bytes/1KB) }
}
function Clean([string]$Text) { [Lait.Integration.ModelGuide]::Clean($Text) }
function Get-Route($Model) { [Lait.Integration.ModelGuide]::For($Model).Route }

if (!$IsWindows) { Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='unsupported';models=@()}) @('This command needs Windows.') 1 }
if ($Action -eq 'installed' -and !$Inspect) {
    $next='./lait models installed --inspect'
    $detail='Dry run: --inspect lists models saved by Foundry Local, LM Studio, Ollama, Hugging Face and llama.cpp in their usual folders. It reads names, sizes and small settings files. It changes nothing, goes online for nothing and runs no model. --duplicates also reads whole files with matching sizes, which can take minutes. --directory PATH looks in one folder you choose instead.'
    Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='preview';models=@();next=$next}) @($detail,"Next: $next") 0
}

try { Add-Type -LiteralPath "$PSScriptRoot/../src/ModelScan/ModelScan.cs","$PSScriptRoot/../src/ModelScan/ModelGuide.cs" -WarningAction SilentlyContinue }
catch { Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='source_unavailable';models=@()}) @('Could not prepare the scanner. Restore src/ModelScan from a trusted checkout and check that local compilation is allowed.') 1 }

$folders=if ($Directory) { ,[Lait.Integration.ModelFolder]::new([Lait.Integration.ModelScan]::Other,$Directory) } else { [Lait.Integration.ModelScan]::DefaultFolders() }
$scan=[Lait.Integration.ModelScan]::Scan([Lait.Integration.ModelFolder[]]$folders,[Threading.CancellationToken]::None)

if ($Directory -and $scan.Folders[0].Status -in 'blocked','not_found') {
    Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='folder_unavailable';models=@()}) @('Could not open that folder. Use the full path of a folder on this PC, not a network drive.') 1
}

if ($Action -eq 'use') {
    $model=@($scan.Models | Where-Object Id -CEQ $Id)
    if ($model.Count -ne 1) {
        Write-Report ([ordered]@{schema='lait-use-1';command=$command;status='not_found';next='./lait models installed --inspect'}) @('No model with that ID. Copy one from ./lait models installed --inspect. If you used --directory there, add it here too.') 1
    }
    $model=$model[0]
    $guide=[Lait.Integration.ModelGuide]::For($model)
    if ($Destination) {
        if ($guide.Status -cnotin 'starter','local_server') {
            Write-Report ([ordered]@{schema='lait-use-1';command=$command;status=$guide.Status;id=$model.Id;route=$guide.Route}) @("No app for this model. $($guide.Route).",$guide.Steps[0]) 1
        }
        # The file holds the model name and folder, so the new app needs no options.
        $framework=if ($guide.Status -ceq 'starter') { 'foundry' } else { 'server' }
        $settings=if ($framework -eq 'foundry') { [ordered]@{model=$model.Name;cache=$(if ($model.Cache) { $model.Cache.Replace('$HOME','%USERPROFILE%') } elseif ($Directory) { $scan.Folders[0].Path } else { '' })} }
            elseif ($model.App -ceq [Lait.Integration.ModelScan]::Ollama) { [ordered]@{app='Ollama';port=11434;model=$model.Name;file=''} }
            else { [ordered]@{app='LM Studio';port=1234;model='';file=[IO.Path]::GetFileName($model.Files[0].Path)} }
        $next=if ($framework -eq 'foundry') { @('./build.ps1      (downloads about 270 MB of packages the first time)','./run.ps1 check  (runs the model once)') }
            else { @("Start $($model.App)$(if ($model.App -ceq 'LM Studio') { ' and its server on the Developer page' })",'./run.ps1 check  (builds the app and runs the model once)') }
        if (!$Apply) {
            Write-Report ([ordered]@{schema='lait-use-1';command=$command;status='preview';id=$model.Id;framework=$framework}) @(
                "Dry run: create an app for $(Clean $model.Name) in $Destination. It uses the model where it is. Nothing is copied, downloaded or run. Add --apply to create it.") 0
        }
        try {
            . "$PSScriptRoot/starter.ps1"
            $supported=@{foundry=@('summarize');server=@('summarize')}
            $target=Get-StarterTarget $Destination
            $null=Write-Starter $target $framework 'summarize' $settings
        } catch { Write-Report ([ordered]@{schema='lait-use-1';command=$command;status='failed'}) @("FAILED: $($_.Exception.Message)") 1 }
        Write-Report ([ordered]@{schema='lait-use-1';command=$command;status='created';id=$model.Id;framework=$framework;next=$next}) @(
            "Created an app for $(Clean $model.Name) in $target. The model was not run.";'';'Next, in that folder:';$next | ForEach-Object { "  $_" }) 0
    }
    $steps=@($guide.Steps)
    if ($model.Format -eq 'GGUF' -and $guide.Status -eq 'untested') { $steps+='Run ./lait models installed --inspect --show-paths to see the file.' }
    $report=[ordered]@{schema='lait-use-1';command=$command;status=$guide.Status;id=$model.Id;app=$model.App;name=$model.Name;format=$model.Format;route=$guide.Route
        steps=$steps;files=@($guide.Files);csharp=$guide.CSharp;javascript=$guide.JavaScript}
    $n=0
    $lines=@(
        Clean $model.Name
        "$($guide.Route)."
        ''
        foreach ($step in $steps) { $n++; "$n. $step" }
        if ($guide.Files.Count) { ''; 'Helper files:'; foreach ($file in $guide.Files) { "  $file" }; ''; 'C#:'; $guide.CSharp -split "`n" | ForEach-Object { "  $_" }; ''; 'JavaScript:'; $guide.JavaScript -split "`n" | ForEach-Object { "  $_" } }
    )
    Write-Report $report $lines 0
}

$groups=$null
if ($Duplicates) {
    if (!$Json) { [Console]::Error.WriteLine('Reading files with matching sizes. Press Ctrl+C to stop.') }
    $groups=[Lait.Integration.ModelScan]::FindDuplicates($scan.Models,$null,[Threading.CancellationToken]::None)
}
$report=[ordered]@{
    schema='lait-installed-1'; command=$command; status='listed'; bytes=$scan.Bytes
    folders=@($scan.Folders | ForEach-Object { $f=[ordered]@{app=$_.App;status=$_.Status;skipped=$_.Skipped}; if ($ShowPaths) { $f.path=$_.Path }; $f })
    models=@($scan.Models | ForEach-Object {
        $m=[ordered]@{id=$_.Id;app=$_.App;name=$_.Name;format=$_.Format;architecture=$_.Architecture;status=$_.Status;bytes=$_.Bytes;route=(Get-Route $_)}
        if ($ShowPaths) { $m.folder=$_.Folder; $m.files=@($_.Files | ForEach-Object Path) }
        $m
    })
}
if ($groups) {
    $report.duplicates=@($groups.Groups | ForEach-Object {
        $g=[ordered]@{bytes=$_.Bytes;copies=$_.Copies.Count;extraBytes=$_.ExtraBytes;models=@($_.ModelIds)}
        if ($ShowPaths) { $g.files=@($_.Copies | ForEach-Object Path) }
        $g
    })
    $report.duplicatesUnreadable=$groups.Unreadable
}
$from=if ($Directory) { " --directory $(if ($ShowPaths) { [Lait.Integration.ModelGuide]::Quote($Directory) } else { 'FOLDER' })" }
$lines=@(
    foreach ($group in $scan.Models | Group-Object App) {
        "$($group.Name)"
        foreach ($m in $group.Group) {
            $kind=if ($m.Architecture) { "$($m.Format), $($m.Architecture)" } else { $m.Format }
            "  $(Clean $m.Name)  |  $(Format-Size $m.Bytes)  |  $kind"
            "    $(Get-Route $m)."
            "    Next: ./lait models use --id $([Lait.Integration.ModelGuide]::Quote($m.Id))$from"
            if ($ShowPaths) { "    Folder: $(Clean $m.Folder)" }
        }
        ''
    }
    foreach ($f in $scan.Folders) {
        switch ($f.Status) {
            'not_found' { "$($f.App): no folder found in the usual place." }
            'empty' { "$($f.App): folder found, no models." }
            'blocked' { "$($f.App): could not open the folder, or it is on a network drive." }
            'limit' { "$($f.App): stopped after 50,000 items. The list may be incomplete." }
        }
        if ($f.Skipped) { "$($f.App): skipped $($f.Skipped) item(s) that could not be read, are online-only or link elsewhere." }
    }
    "$($scan.Models.Count) model(s), $(Format-Size $scan.Bytes) in total."
    if ($groups) {
        if (!$groups.Groups.Count) { 'No duplicate model files found.' }
        foreach ($g in $groups.Groups) {
            "Duplicate: $($g.Copies.Count) copies of one $(Format-Size $g.Bytes) file. The extra copies use $(Format-Size $g.ExtraBytes)."
            foreach ($id in $g.ModelIds) { "  $(Clean $id)" }
            if ($ShowPaths) { foreach ($c in $g.Copies) { "  $(Clean $c.Path)" } }
        }
        if ($groups.Groups.Count) { 'Nothing was changed. To free space, remove a model in the app it belongs to.' }
        if ($groups.Unreadable) { "$($groups.Unreadable) file(s) could not be compared." }
    }
    if ($scan.Models.Count) { 'Run a Next line to see how to use that model. It changes nothing.'; if ($Directory -and !$ShowPaths) { 'Replace FOLDER with the folder you looked in.' } }
)
Write-Report $report $lines 0
