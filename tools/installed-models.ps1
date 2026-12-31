#Requires -Version 7.4
# Lists models other apps saved on this PC. Read-only. Run in its own process, because it compiles a type.
param([ValidateSet('installed','use')][string]$Action='installed',[string]$Id,[string]$Directory,
    [switch]$Inspect,[switch]$Duplicates,[switch]$ShowPaths,[switch]$Json)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$command="models $Action"

function Write-Report($Report,[string[]]$Lines,[int]$Code) {
    if ($Json) { $Report | ConvertTo-Json -Depth 6 -Compress } elseif ($Code) { [Console]::Error.WriteLine($Lines -join "`n") } else { $Lines }
    exit $Code
}
function Format-Size([long]$Bytes) {
    if ($Bytes -ge 1e9) { '{0:0.0} GB' -f ($Bytes/1e9) } elseif ($Bytes -ge 1e6) { '{0:0} MB' -f ($Bytes/1e6) } else { '{0:0} KB' -f [Math]::Ceiling($Bytes/1e3) }
}
# Names come from files other people made. Keep control characters out of the terminal.
function Clean([string]$Text) { [regex]::Replace($Text,'[\p{C}\p{Zl}\p{Zp}]','?') }
function Get-Route($Model) {
    if ($Model.Status -eq 'online') { return 'Not saved on this PC. Ollama runs it online' }
    if ($Model.Status -ne 'ready') { return 'Files are missing or could not be read' }
    switch ($Model.Format) {
        'Foundry Local' { 'Should run with Foundry Local' }
        'GGUF' {
            if ($Model.App -in 'Ollama','LM Studio') { "Should run in $($Model.App)" }
            else { 'May run in llama.cpp, if it supports this kind of model' }
        }
        'ONNX' { 'May run with Windows ML or ONNX Runtime' }
        default { 'No ready route in this toolkit' }
    }
}

if (!$IsWindows) { Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='unsupported';models=@()}) @('This command needs Windows.') 1 }
if ($Action -eq 'installed' -and !$Inspect) {
    $next='./lait models installed --inspect'
    $detail='Dry run: --inspect lists models saved by Foundry Local, LM Studio, Ollama, Hugging Face and llama.cpp in their usual folders. It reads names, sizes and small settings files. It changes nothing, goes online for nothing and runs no model. --duplicates also reads whole files with matching sizes, which can take minutes. --directory PATH looks in one folder you choose instead.'
    Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='preview';models=@();next=$next}) @($detail,"Next: $next") 0
}

try { Add-Type -LiteralPath "$PSScriptRoot/../src/ModelScan/ModelScan.cs" -WarningAction SilentlyContinue }
catch { Write-Report ([ordered]@{schema='lait-installed-1';command=$command;status='source_unavailable';models=@()}) @('Could not prepare the scanner. Restore src/ModelScan/ModelScan.cs from a trusted checkout and check that local compilation is allowed.') 1 }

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
    $route=Get-Route $model
    $steps=@(); $files=@(); $status='untested'
    if ($model.Status -ne 'ready') {
        $status='unavailable'
        $steps=if ($model.Status -eq 'online') { @('Choose a model whose files are saved on this PC.') } else { @("Open $($model.App) and check or download this model again.",'Then run ./lait models installed --inspect.') }
    } elseif ($model.Format -eq 'Foundry Local') {
        $status='starter'
        $steps=@(
            'Preview a new app: ./lait new summarize'
            'Follow docs/starters.md to create and build it.'
            "Use this model with it: --model $($model.Name)"
        )
    } elseif ($model.Format -eq 'GGUF' -and $model.App -in 'Ollama','LM Studio') {
        $status='local_server'
        $port=if ($model.App -eq 'Ollama') { 11434 } else { 1234 }
        $files=@('src/LocalServer/LocalServer.cs','src/LocalServer/local-server.mjs')
        $start=if ($model.App -eq 'Ollama') { 'Start Ollama.' } else { 'In LM Studio, start the local server on the Developer page.' }
        $name=if ($model.App -eq 'Ollama') { $model.Name } else { 'NAME' }
        $steps=@(
            $start
            'Copy one file into your project: src/LocalServer/LocalServer.cs for .NET 8 or later, or src/LocalServer/local-server.mjs for Node.js.'
            "C#:  using var server = new Lait.Integration.LocalServer($port);"
            '     Console.WriteLine(string.Join("\n", await server.ListAsync()));'
            "     Console.WriteLine(await server.AskAsync(`"$name`", `"Say hello.`"));"
            "JS:  import { listModels, ask } from './local-server.mjs';"
            "     console.log(await listModels($port));"
            "     console.log(await ask($port, '$name', 'Say hello.'));"
        )
        if ($model.App -eq 'LM Studio') { $steps+='LM Studio uses its own short names. Run the list line first and use the name it shows in place of NAME.' }
        $steps+="Your code only contacts this PC, but $($model.App) can be set up to use online models. Check its settings before sending private text."
        $steps+='If your PC uses a different port, change the number.'
    } elseif ($model.Format -eq 'GGUF') {
        $steps=@('llama.cpp can open this file directly: llama-server -m FILE','Run ./lait models installed --inspect --show-paths to see the file.','This route has not been tested by the toolkit.')
    } elseif ($model.Format -eq 'ONNX') {
        $steps=@('Read examples/windows-ml-providers/README.md for running an ONNX model with Windows ML.','Find out what the model expects as input and gives as output from its publisher. The toolkit cannot tell you that from the file.')
    } else {
        $status='none'
        $steps=@("The toolkit has no ready route for $($model.Format) files.",'Look for a GGUF or ONNX version from the same publisher.')
    }
    $report=[ordered]@{schema='lait-use-1';command=$command;status=$status;id=$model.Id;app=$model.App;name=$model.Name;format=$model.Format;route=$route;files=$files;steps=$steps}
    $n=0
    Write-Report $report (@((Clean $model.Name),"$route.",'') + @($steps | ForEach-Object { if ($_ -match '^(C#:|JS:|     )') { "   $(Clean $_)" } else { $n++; "$n. $(Clean $_)" } })) 0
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
$lines=@(
    foreach ($group in $scan.Models | Group-Object App) {
        "$($group.Name)"
        foreach ($m in $group.Group) {
            $kind=if ($m.Architecture) { "$($m.Format), $($m.Architecture)" } else { $m.Format }
            "  $(Clean $m.Name)  |  $(Format-Size $m.Bytes)  |  $kind"
            "    $(Get-Route $m)."
            "    ID: $(Clean $m.Id)"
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
    if ($scan.Models.Count) { 'Next: ./lait models use --id ID' }
)
Write-Report $report $lines 0
