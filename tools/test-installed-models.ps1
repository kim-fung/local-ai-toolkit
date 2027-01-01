#Requires -Version 7.4
# Uses made-up folders and files only. It never looks in the real model folders.
$ErrorActionPreference='Stop'
if (!$IsWindows) { 'SKIPPED: installed model checks require Windows.'; exit 0 }
$repo=Split-Path $PSScriptRoot
$scratch=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/installed $([guid]::NewGuid())"
$userHome="$scratch/home"
$settings='USERPROFILE','OLLAMA_MODELS','HF_HOME','HF_HUB_CACHE','HUGGINGFACE_HUB_CACHE','LLAMA_CACHE'
$prior=@{}
$cases=0
function Assert([bool]$Ok,[string]$What) { if (!$Ok) { throw "Failed: $What" }; $script:cases++ }
function Put([string]$Path,[byte[]]$Bytes) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllBytes($Path,$Bytes)
}
function Put-Text([string]$Path,[string]$Text) { Put $Path ([Text.Encoding]::UTF8.GetBytes($Text)) }
function New-Gguf([string]$Kind,[int]$Size,[byte]$Fill=7) {
    $s=[IO.MemoryStream]::new(); $w=[IO.BinaryWriter]::new($s)
    $w.Write([Text.Encoding]::ASCII.GetBytes('GGUF')); $w.Write([uint32]3); $w.Write([uint64]0); $w.Write([uint64]2)
    foreach ($pair in @('general.alignment',32),@('general.architecture',$Kind)) {
        $key=[Text.Encoding]::UTF8.GetBytes($pair[0]); $w.Write([uint64]$key.Length); $w.Write($key)
        if ($pair[1] -is [int]) { $w.Write([uint32]4); $w.Write([uint32]$pair[1]) }
        else { $v=[Text.Encoding]::UTF8.GetBytes($pair[1]); $w.Write([uint32]8); $w.Write([uint64]$v.Length); $w.Write($v) }
    }
    $w.Flush(); $bytes=[byte[]]::new($Size); [Array]::Fill($bytes,$Fill); [Array]::Copy($s.ToArray(),$bytes,$s.Length)
    ,$bytes
}
function Get-Digest([byte[]]$Bytes) { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant() }
function Add-Blob([byte[]]$Bytes) { $d=Get-Digest $Bytes; Put "$userHome/.ollama/models/blobs/sha256-$d" $Bytes; @{digest="sha256:$d";size=$Bytes.Length} }
function Add-Tag([string]$Store,[string]$Tag,$Manifest) { Put-Text "$userHome/.ollama/models/$Store/$Tag" ($Manifest | ConvertTo-Json -Depth 6) }
function Layer([string]$Kind,$Blob) { @{mediaType="application/vnd.ollama.image.$Kind";digest=$Blob.digest;size=$Blob.size} }
function Run([int]$Code,[string[]]$Tokens) {
    $out=@(& pwsh -NoProfile -NonInteractive -File "$repo/lait.ps1" models @Tokens 2>&1)
    if ($LASTEXITCODE -ne $Code) { throw "Exit $LASTEXITCODE for [$Tokens]: $out" }
    $script:cases++
    ,$out
}
function Read-List([string[]]$Extra=@()) { ((Run 0 (@('installed','--inspect','--json')+$Extra)) -join "`n") | ConvertFrom-Json }
# Reads each time and hash by path, because a folder listing can show older times. PowerShell writes its own files elsewhere in this home.
function Snapshot {
    @(Get-ChildItem -LiteralPath "$userHome/.foundry","$userHome/.LaitFoundryStarter","$userHome/.lmstudio","$userHome/.ollama","$userHome/.cache" -Recurse -Force | Sort-Object FullName | ForEach-Object {
        $hash=if (!$_.PSIsContainer -and !$_.LinkType) { (Get-FileHash -LiteralPath $_.FullName).Hash }
        "$($_.FullName)|$([IO.File]::GetAttributes($_.FullName))|$([IO.File]::GetLastWriteTimeUtc($_.FullName).Ticks)|$hash"
    }) -join "`n"
}

try {
    foreach ($name in $settings) { $prior[$name]=[Environment]::GetEnvironmentVariable($name); [Environment]::SetEnvironmentVariable($name,$null) }
    $env:USERPROFILE=$userHome
    [void][IO.Directory]::CreateDirectory($userHome)

    # Nothing installed is an ordinary answer.
    $none=Read-List
    Assert ($none.models.Count -eq 0 -and $none.folders.Count -eq 4 -and !@($none.folders.status -ne 'not_found').Count) 'no model apps'

    # Foundry Local
    $foundry="$userHome/.foundry/cache/models/Microsoft/tiny-cpu-3/v3"
    Put-Text "$foundry/inference_model.json" '{"Name":"tiny-cpu:3","PromptTemplate":null}'
    Put "$foundry/model.onnx" ([byte[]]::new(1000)); Put "$foundry/model.onnx.data" ([byte[]]::new(5000))
    Put-Text "$userHome/.foundry/cache/models/Microsoft/broken/v1/inference_model.json" '{not json'

    # An app built with the Foundry Local SDK keeps its own models. This one has a copy of the same model. The other folders hold none.
    Put-Text "$userHome/.LaitFoundryStarter/cache/models/Microsoft/tiny-cpu-3/v3/inference_model.json" '{"Name":"tiny-cpu:3","PromptTemplate":null}'
    Put "$userHome/.LaitFoundryStarter/cache/models/Microsoft/tiny-cpu-3/v3/model.onnx" ([byte[]]::new(1000))
    [void][IO.Directory]::CreateDirectory("$userHome/.other/cache/models/empty")
    # A name chosen to break a pasted command.
    Put-Text "$userHome/.foundry/cache/models/Microsoft/odd/v1/inference_model.json" '{"Name":"odd\u0027; $(calc) \u0022x:1"}'
    Put "$userHome/.foundry/cache/models/Microsoft/odd/v1/model.onnx" ([byte[]]::new(10))

    # LM Studio: a shared file, a vision add-on, split parts, a missing part and a file that is not a model.
    $shared=New-Gguf 'llama' 3000000
    $lm="$userHome/.lmstudio/models"
    Put "$lm/maker/One-GGUF/One-Q4.gguf" $shared
    Put "$lm/maker/One-GGUF/mmproj-One.gguf" (New-Gguf 'clip' 2000)
    foreach ($n in 1,2) { Put "$lm/maker/Parts/Big-0000$n-of-00002.gguf" (New-Gguf 'qwen3' (4000+$n)) }
    Put "$lm/maker/Gap/Gap-00001-of-00003.gguf" (New-Gguf 'qwen3' 4000)
    # The right number of parts, but not the right parts.
    foreach ($n in 1,3) { Put "$lm/maker/Skip/Skip-0000$n-of-00002.gguf" (New-Gguf 'qwen3' (4100+$n)) }
    Put "$lm/maker/Embed/nomic-embed-text.gguf" (New-Gguf 'nomic-bert' 4200)
    Put-Text "$lm/maker/Fake/Fake.gguf" 'this is not a model file at all'
    # Same size as the shared file, with a different last byte.
    $close=[byte[]]$shared.Clone(); $close[-1]=1
    Put "$lm/maker/Close/Close.gguf" $close
    # A second name for the same data is not wasted space.
    $null=New-Item -ItemType HardLink -Path "$lm/maker/One-GGUF/Two-Q4.gguf" -Target "$lm/maker/One-GGUF/One-Q4.gguf"

    # A path over 260 characters.
    $deep="$lm/maker/$('long-folder-name-' * 8)/$('long-model-name-' * 8)"
    Put "$deep.gguf" (New-Gguf 'llama' 5000)

    # Ollama: old layout, new layout, a list of engines, an online model, missing data and a hostile digest.
    $weights=Add-Blob $shared
    $extra=Add-Blob (New-Gguf 'clip' 2500)
    $plain=@{schemaVersion=2;layers=@((Layer 'projector' $extra),(Layer 'model' $weights),(Layer 'license' $extra))}
    Add-Tag 'manifests' 'registry.ollama.ai/library/old/latest' $plain
    Add-Tag 'manifests-v2' 'ollama.com/library/new/1b' $plain
    Add-Tag 'manifests' 'registry.ollama.ai/library/new/1b' @{schemaVersion=2;layers=@()}
    $child=Add-Blob ([Text.Encoding]::UTF8.GetBytes(($plain | ConvertTo-Json -Depth 6)))
    Add-Tag 'manifests-v2' 'ollama.com/someone/listed/2b' @{schemaVersion=2;manifests=@(@{digest=('sha256:'+'a'*64);runner='mlx'},@{digest=$child.digest;runner='llamacpp'})}
    Add-Tag 'manifests-v2' 'ollama.com/library/far/cloud' @{schemaVersion=2;layers=@()}
    Add-Tag 'manifests-v2' 'ollama.com/library/gone/latest' @{schemaVersion=2;layers=@(@{mediaType='application/vnd.ollama.image.model';digest='sha256:'+'b'*64;size=9})}
    Add-Tag 'manifests-v2' 'ollama.com/library/bad/latest' @{schemaVersion=2;layers=@(@{mediaType='application/vnd.ollama.image.model';digest='sha256:../../../secret';size=9})}
    Put-Text "$userHome/.ollama/models/manifests-v2/ollama.com/library/junk/latest" '[1,2'

    # Hugging Face: real files in a version folder, as on a PC without links.
    $hub="$userHome/.cache/huggingface/hub"
    Put "$hub/models--org--copy/snapshots/1111111111/copy-Q4.gguf" $shared
    Put "$hub/models--org--tensors/snapshots/2222222222/model.safetensors" ([byte[]]::new(700))
    Put "$hub/models--org--graph/snapshots/3333333333/onnx/model.onnx" ([byte[]]::new(300))
    Put "$hub/models--org--graph/snapshots/3333333333/onnx/model.onnx_data" ([byte[]]::new(400))
    Put-Text "$hub/models--org--words/snapshots/4444444444/config.json" '{}'
    Put "$hub/datasets--org--rows/snapshots/5555555555/rows.gguf" $shared

    # Links need Developer Mode or an administrator, so these checks only run where Windows allows them.
    Put "$scratch/outside/secret.gguf" (New-Gguf 'llama' 9000)
    $links=$true
    try {
        Put "$hub/models--org--linked/blobs/abc" (New-Gguf 'gemma3' 6000)
        foreach ($rev in '6666666666','7777777777') {
            [void][IO.Directory]::CreateDirectory("$hub/models--org--linked/snapshots/$rev")
            $null=New-Item -ItemType SymbolicLink -Path "$hub/models--org--linked/snapshots/$rev/linked.gguf" -Target '..\..\blobs\abc'
        }
        [void][IO.Directory]::CreateDirectory("$lm/maker/Escape")
        $null=New-Item -ItemType SymbolicLink -Path "$lm/maker/Escape/Escape.gguf" -Target "$scratch/outside/secret.gguf"
    } catch { $links=$false; [IO.Directory]::Delete("$hub/models--org--linked",$true) }
    # Junctions need no special rights. The scan must not enter one.
    $null=New-Item -ItemType Junction -Path "$lm/maker/Junction" -Target "$scratch/outside"

    $before=Snapshot
    $r=Read-List
    $m=@{}; foreach ($x in $r.models) { Assert (!$m.ContainsKey($x.id)) "unique ID $($x.id)"; $m[$x.id]=$x }
    $one=$m['lm-studio:maker/One-GGUF/One-Q4.gguf']
    $twins='foundry-local:tiny-cpu:3@1','foundry-local:tiny-cpu:3@2'
    Assert (($m[$twins].bytes | Sort-Object) -join ',' -eq '1043,6043' -and !@($m[$twins].status -ne 'ready').Count) 'Foundry Local model and size, in both folders'
    Assert (@($r.folders | Where-Object app -eq 'Foundry Local').Count -eq 2) 'folders without models are not listed'
    Assert ($m['lm-studio:maker/Skip/Skip-00001-of-00002.gguf'].status -eq 'incomplete') 'wrong part number'
    Assert ($one.bytes -eq 3002000 -and $one.architecture -eq 'llama' -and $one.route -match 'LM Studio') 'vision add-on belongs to its model'
    Assert ($m['lm-studio:maker/Parts/Big-00001-of-00002.gguf'].bytes -eq 8003 -and $m['lm-studio:maker/Parts/Big-00001-of-00002.gguf'].name -eq 'Big') 'split parts are one model'
    Assert ("$deep.gguf".Length -gt 260 -and @($r.models | Where-Object { $_.id -match 'long-model-name' -and $_.status -eq 'ready' -and $_.bytes -eq 5000 }).Count -eq 1) 'long path'
    Assert ($m['lm-studio:maker/Gap/Gap-00001-of-00003.gguf'].status -eq 'incomplete') 'missing part'
    Assert ($m['lm-studio:maker/Fake/Fake.gguf'].status -eq 'unreadable') 'not a model file'
    Assert ($m['ollama:old:latest'].architecture -eq 'llama' -and $m['ollama:old:latest'].bytes -eq 3002500) 'older Ollama layout'
    Assert ($m['ollama:new:1b'].status -eq 'ready') 'newer Ollama layout wins'
    Assert ($m['ollama:someone/listed:2b'].status -eq 'ready') 'Ollama list of engines'
    Assert ($m['ollama:far:cloud'].status -eq 'online' -and $m['ollama:far:cloud'].route -match 'online') 'online Ollama model'
    Assert ($m['ollama:gone:latest'].status -eq 'incomplete' -and $m['ollama:bad:latest'].status -eq 'incomplete' -and $m['ollama:junk:latest'].status -eq 'unreadable') 'damaged Ollama models'
    Assert ($m['hugging-face:org/graph/onnx/model.onnx'].bytes -eq 700) 'ONNX with separate data'
    Assert ($m['hugging-face:org/tensors/safetensors'].name -eq 'org/tensors' -and $m['hugging-face:org/tensors/safetensors'].route -match 'No ready route') 'Safetensors'
    Assert (!@($r.models.id -match 'words|rows|Junction|outside').Count) 'no settings, datasets or linked folders'
    Assert (@($r.folders | Where-Object app -eq 'LM Studio').skipped -ge 1) 'skipped items are reported'
    Assert (($r | ConvertTo-Json -Depth 6) -notmatch [regex]::Escape($scratch.Replace('\','\\')) -and ($r | ConvertTo-Json -Depth 6) -notmatch 'home') 'no folder paths unless asked'
    if ($links) {
        Assert (@($r.models.id -like '*org/linked*').Count -eq 1 -and $m['hugging-face:org/linked/linked.gguf'].bytes -eq 6000) 'two versions of the same data'
        Assert ($m['lm-studio:maker/Escape/Escape.gguf'].status -eq 'incomplete' -and $m['lm-studio:maker/Escape/Escape.gguf'].bytes -eq 0) 'link that leaves the folder'
    }

    # The same data is in LM Studio, Ollama and Hugging Face: three copies, although six models use it.
    $d=Read-List '--duplicates'
    Assert ($d.duplicates.Count -eq 1 -and $d.duplicates[0].copies -eq 3 -and $d.duplicates[0].extraBytes -eq 6000000 -and $d.duplicatesUnreadable -eq 0) 'one group with three copies'
    Assert ('lm-studio:maker/One-GGUF/Two-Q4.gguf' -in $d.duplicates[0].models -and 'lm-studio:maker/Close/Close.gguf' -notin $d.duplicates[0].models) 'linked names kept, close match rejected'
    Assert ((Read-List '--show-paths').models[0].folder -like "*home*") 'paths when asked'
    $held=[IO.File]::Open("$hub/models--org--copy/snapshots/1111111111/copy-Q4.gguf",'Open','Read','None')
    try { Assert ((Read-List '--duplicates').duplicates[0].copies -eq 2) 'a locked file does not stop the check' } finally { $held.Dispose() }

    # Settings that move folders.
    $env:OLLAMA_MODELS="$scratch/none"; $env:HF_HOME="$scratch/hf"
    Put "$scratch/hf/hub/models--org--moved/snapshots/8888888888/moved.gguf" (New-Gguf 'phi3' 900)
    $moved=Read-List
    Assert (@($moved.models | Where-Object app -eq 'Ollama').Count -eq 0 -and 'hugging-face:org/moved/moved.gguf' -in $moved.models.id) 'folder settings'
    $env:OLLAMA_MODELS=$env:HF_HOME=$null

    # Other folders and refusals.
    Put "$scratch/mine/a/net.onnx" ([byte[]]::new(64))
    Assert ((Read-List '--directory',"$scratch/mine").models[0].id -eq 'other-folder:a/net.onnx') 'chosen folder'
    Assert ((Read-List '--directory',"$userHome/.foundry/cache/models").models.id -contains 'other-folder:tiny-cpu:3') 'a chosen Foundry folder keeps its model names'
    $chosen="$userHome/.foundry/cache/models"
    $text=(Run 0 @('installed','--inspect','--directory',$chosen)) -join "`n"
    Assert ($text -cmatch 'Next: \./lait models use --id other-folder:tiny-cpu:3 --directory FOLDER' -and $text -notlike "*$chosen*") 'next command hides the folder'
    Assert (((Run 0 @('installed','--inspect','--directory',$chosen,'--show-paths')) -join "`n").Contains("--directory '$chosen'") -or ((Run 0 @('installed','--inspect','--directory',$chosen,'--show-paths')) -join "`n").Contains("--directory $chosen")) 'next command shows the folder when asked'
    Assert (((Run 0 @('use','--id','other-folder:tiny-cpu:3','--directory',$chosen)) -join ' ') -cmatch '--id other-folder:tiny-cpu:3 --directory FOLDER --destination') 'steps keep the folder'
    foreach ($bad in 'relative','\\127.0.0.1\share\models',"$scratch/missing") { $null=Run 1 @('installed','--inspect','--directory',$bad,'--json') }
    $null=Run 2 @('installed','--duplicates'); $null=Run 2 @('installed','--show-paths'); $null=Run 2 @('use'); $null=Run 2 @('installed','--delete')
    Assert (((Run 0 @('installed')) -join ' ') -match 'Dry run') 'preview reads nothing'

    # Next steps for each kind of model.
    foreach ($case in @(
        @('foundry-local:tiny-cpu:3@1','starter','--id foundry-local:tiny-cpu:3@1 --destination'), @('lm-studio:maker/Embed/nomic-embed-text.gguf','not_chat','v1/embeddings'), @('ollama:new:1b','local_server','11434'), @('lm-studio:maker/One-GGUF/One-Q4.gguf','local_server','1234'),
        @('hugging-face:org/copy/copy-Q4.gguf','untested','llama-server'), @('hugging-face:org/graph/onnx/model.onnx','untested','Windows ML'),
        @('hugging-face:org/tensors/safetensors','none','no ready route'), @('ollama:far:cloud','unavailable','saved on this PC'), @('ollama:gone:latest','unavailable','download')
    )) {
        $use=((Run 0 @('use','--id',$case[0],'--json')) -join "`n") | ConvertFrom-Json
        Assert ($use.status -ceq $case[1] -and ($use | ConvertTo-Json) -match $case[2]) "next steps for $($case[0])"
        foreach ($file in $use.files) { Assert (Test-Path -LiteralPath "$repo/$file" -PathType Leaf) "code file $file" }
    }
    $null=Run 1 @('use','--id','ollama:nothing:here')
    # What the finder says works with the app it creates.
    $places=foreach ($twin in $twins) {
        $use=((Run 0 @('use','--id',$twin,'--json')) -join "`n") | ConvertFrom-Json
        if ($use.steps[1] -notmatch '--model tiny-cpu:3 --cache "\$HOME\\(\.\w+)\\cache\\models"') { throw "Foundry command: $($use.steps[1])" }
        $Matches[1]
    }
    Assert (($places | Sort-Object) -join ',' -ieq '.foundry,.LaitFoundryStarter') 'each copy names its own folder'
    $odd=((Run 0 @('use','--id',($r.models.id -like '*calc*:1')[0],'--json')) -join "`n") | ConvertFrom-Json
    Assert ($odd.steps[0] -match "--id '") 'unusual names are quoted'
    foreach ($step in $odd.steps[0],$odd.steps[1]) {
        $errors=$null; $tokens=$null
        $tree=[Management.Automation.Language.Parser]::ParseInput(($step -replace '^.*?(?:: |add: )(?=\./|--)','x '),[ref]$tokens,[ref]$errors)
        Assert (!$errors.Count -and !$tree.FindAll({$args[0] -is [Management.Automation.Language.SubExpressionAst]},$true).Count) 'a pasted name cannot run code'
    }
    foreach ($case in @(
        @($twins[0],'foundry','"model": "tiny-cpu:3",\s+"cache": "%USERPROFILE%\\\\\.\w+\\\\cache\\\\models"'), @('ollama:new:1b','server','"app": "Ollama",\s+"port": 11434,\s+"model": "new:1b"'),
        @('lm-studio:maker/One-GGUF/One-Q4.gguf','server','"port": 1234,\s+"model": "",\s+"file": "One-Q4.gguf"')
    )) {
        $made="$scratch/made $($case[1]) $cases"
        Assert (((Run 0 @('use','--id',$case[0],'--destination',$made)) -join ' ') -match 'Dry run' -and !(Test-Path -LiteralPath $made)) 'preview creates nothing'
        $null=Run 0 @('use','--id',$case[0],'--destination',$made,'--apply')
        Assert ([IO.File]::ReadAllText("$made/model.json") -match $case[2] -and (Get-Content -Raw "$made/lait-project.json" | ConvertFrom-Json).framework -ceq $case[1]) "app for $($case[0])"
        $null=& pwsh -NoProfile -NonInteractive -File "$repo/lait.ps1" validate --project $made; Assert (!$LASTEXITCODE) 'valid app'
        $null=Run 1 @('use','--id',$case[0],'--destination',$made,'--apply')
    }
    foreach ($id in 'lm-studio:maker/Embed/nomic-embed-text.gguf','hugging-face:org/tensors/safetensors','ollama:gone:latest') { $null=Run 1 @('use','--id',$id,'--destination',"$scratch/no",'--apply') }
    $null=Run 2 @('use','--id','ollama:new:1b','--apply')
    Assert ((Snapshot) -ceq $before) 'nothing changed'

    # Stop during the duplicate check.
    Add-Type -LiteralPath "$repo/src/ModelScan/ModelScan.cs" -WarningAction SilentlyContinue
    $scan=[Lait.Integration.ModelScan]::Scan([Lait.Integration.ModelScan]::DefaultFolders(),[Threading.CancellationToken]::None)
    $stop=[Threading.CancellationTokenSource]::new(); $stop.Cancel(); $stopped=$false
    try { $null=[Lait.Integration.ModelScan]::FindDuplicates($scan.Models,$null,$stop.Token) } catch { $stopped=$_.Exception.InnerException -is [OperationCanceledException] }
    Assert $stopped 'cancel'
    "PASS: $cases installed model checks with made-up files. Links checked: $links."
} finally {
    foreach ($name in $settings) { [Environment]::SetEnvironmentVariable($name,$prior[$name]) }
    if (Test-Path -LiteralPath "$userHome/.lmstudio/models/maker/Junction") { [IO.Directory]::Delete("$userHome/.lmstudio/models/maker/Junction") }
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
}