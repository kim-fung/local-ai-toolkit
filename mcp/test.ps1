#Requires -Version 7.4
# Drives the built server over real stdio. No network, models or packages.
param([ValidateSet('net10.0','net11.0')][string]$Framework=$(if ((dotnet --version) -like '10.*') { 'net10.0' } else { 'net11.0' }))
$ErrorActionPreference='Stop'
$bin="$PSScriptRoot/bin/Release/$Framework"
if (!(Test-Path -LiteralPath "$bin/lait-mcp.exe")) { throw 'Build first: dotnet build ./mcp/lait-mcp.csproj -c Release --disable-build-servers' }
$modern='2026-07-28'
$prefix='io.modelcontextprotocol/'
$meta=@{"${prefix}protocolVersion"=$modern;"${prefix}clientCapabilities"=@{};"${prefix}clientInfo"=@{name='test';version='1'}}
$fixture=Join-Path "$PSScriptRoot/obj" "decoy $([guid]::NewGuid().ToString('N'))"
$work=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/mcp-$([guid]::NewGuid().ToString('N'))"
$servers=[Collections.Generic.List[object]]::new()

function Assert([bool]$Condition,[string]$Label) {
    if (!$Condition) { throw "FAILED: $Label" }
    "PASS $Label"
}

function Start-Server([string]$Exe,[hashtable]$Environment=@{}) {
    $start=[Diagnostics.ProcessStartInfo]::new($Exe)
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.WorkingDirectory=$work
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $start.StandardInputEncoding=$start.StandardOutputEncoding=$start.StandardErrorEncoding=[Text.UTF8Encoding]::new($false)
    foreach ($key in $Environment.Keys) { $start.Environment[$key]=$Environment[$key] }
    $process=[Diagnostics.Process]::Start($start)
    $server=[pscustomobject]@{Process=$process;Errors=$process.StandardError.ReadToEndAsync();Next=0;Pending=$null}
    $servers.Add($server)
    $server
}

function Send-Line($Server,[string]$Line) {
    $Server.Process.StandardInput.Write("$Line`n")
    $Server.Process.StandardInput.Flush()
}

function Read-Message($Server,[int]$Milliseconds=30000) {
    # Keep an unfinished read for the next call. Returns null when nothing arrives.
    if (!$Server.Pending) { $Server.Pending=$Server.Process.StandardOutput.ReadLineAsync() }
    if (!$Server.Pending.Wait($Milliseconds)) { return }
    $line=$Server.Pending.Result
    $Server.Pending=$null
    if ($null -eq $line) { throw 'Server closed stdout' }
    $message=ConvertFrom-Json -InputObject $line -AsHashtable -Depth 32
    if ($message.jsonrpc -cne '2.0') { throw 'Unexpected text on stdout' }
    $message
}

function Send-Request($Server,[string]$Method,[hashtable]$Params=@{},[switch]$Legacy) {
    $id=++$Server.Next
    $body=$Params.Clone()
    if (!$Legacy) { $body._meta=$meta }
    Send-Line $Server (ConvertTo-Json -Compress -Depth 16 @{jsonrpc='2.0';id=$id;method=$Method;params=$body})
    $id
}

function Invoke-Request($Server,[string]$Method,[hashtable]$Params=@{},[switch]$Legacy) {
    $id=Send-Request $Server $Method $Params -Legacy:$Legacy
    $reply=Read-Message $Server
    if (!$reply -or $reply.id -ne $id) { throw "No reply to $Method" }
    $reply
}

function Invoke-Tool($Server,[string]$Name,[hashtable]$Arguments=@{},[switch]$Legacy) {
    (Invoke-Request $Server 'tools/call' @{name=$Name;arguments=$Arguments} -Legacy:$Legacy).result
}

function Send-Raw($Server,[string]$Line) {
    Send-Line $Server $Line
    Read-Message $Server
}

function Stop-Server($Server) {
    $Server.Process.StandardInput.Close()
    if (!$Server.Process.WaitForExit(5000)) { throw 'Server kept running after stdin closed' }
    $Server.Process.ExitCode
}

function Wait-Until([scriptblock]$Check) {
    for ($n=0; $n -lt 100; $n++) { if (& $Check) { return $true }; Start-Sleep -Milliseconds 100 }
    $false
}

function Get-Snapshot([string]$Path) {
    (Get-ChildItem -LiteralPath $Path -Recurse -Force | Sort-Object FullName | ForEach-Object {
        $_.Refresh() # Directory listings can return a cached folder timestamp.
        "$($_.FullName)|$($_.LastWriteTimeUtc.Ticks)|$(if (!$_.PSIsContainer) { (Get-FileHash -LiteralPath $_.FullName).Hash })"
    }) -join "`n"
}

function Get-Sleeper([string]$Name) {
    # Two process IDs: the command and a process it started.
    if (!(Wait-Until { (Test-Path -LiteralPath "$fixture/$Name.pid") -and @(Get-Content -LiteralPath "$fixture/$Name.pid").Count -eq 2 })) { throw 'Decoy did not start' }
    [int[]](Get-Content -LiteralPath "$fixture/$Name.pid")
}

function Test-Protocol {
    $server=Start-Server "$bin/lait-mcp.exe"
    $reply=Invoke-Request $server 'tools/list' -Legacy
    Assert ($reply.error.code -eq -32602) 'request before initialization or version metadata is refused'
    Assert ((Send-Raw $server '{"jsonrpc":"2.0","id":"p","method":"ping"}').id -ceq 'p') 'ping works before initialization'

    $reply=Invoke-Request $server 'server/discover'
    Assert ($reply.result.supportedVersions -contains $modern -and $reply.result.resultType -ceq 'complete' -and
        $reply.result.capabilities.Contains('tools') -and $reply.result.ttlMs -ge 0 -and $reply.result.cacheScope -ceq 'public' -and
        $reply.result._meta["${prefix}serverInfo"].name -ceq 'local-ai-toolkit') 'server/discover reports version, capability, caching and identity'

    $reply=Send-Raw $server "{""jsonrpc"":""2.0"",""id"":7,""method"":""tools/list"",""params"":{""_meta"":{""${prefix}protocolVersion"":""1900-01-01""}}}"
    Assert ($reply.error.code -eq -32022 -and $reply.error.data.requested -ceq '1900-01-01' -and $reply.error.data.supported -contains $modern) 'unsupported version lists supported versions'
    $reply=Send-Raw $server "{""jsonrpc"":""2.0"",""id"":7,""method"":""tools/list"",""params"":{""_meta"":{""${prefix}protocolVersion"":""$modern""}}}"
    Assert ($reply.error.code -eq -32602) 'missing client capabilities are refused'

    $malformed=[ordered]@{
        '{"jsonrpc":'=-32700; '[]'=-32600; '"text"'=-32600; '{"jsonrpc":"1.0","id":1,"method":"ping"}'=-32600
        '{"jsonrpc":"2.0","id":null,"method":"ping"}'=-32600; '{"jsonrpc":"2.0","id":1.5,"method":"ping"}'=-32600
        '{"jsonrpc":"2.0","id":1,"method":7}'=-32600; '{"jsonrpc":"2.0","id":1,"method":"\ud800"}'=-32600
        '{"jsonrpc":"2.0","id":1,"method":"ping","params":[]}'=-32602
    }
    foreach ($line in $malformed.Keys) { if ((Send-Raw $server $line).error.code -ne $malformed[$line]) { throw "Wrong error for $line" } }
    Assert $true "$($malformed.Count) malformed messages return the matching JSON-RPC error"
    Assert ((Send-Raw $server ('{"jsonrpc":"2.0","id":1,"method":"' + ('x' * 1100000) + '"}')).error.code -eq -32600) 'oversized message is refused and the next one is still read'

    Assert ((Invoke-Request $server 'resources/list').error.code -eq -32601) 'unknown method'
    Assert ((Invoke-Request $server 'ping').error.code -eq -32601) "ping is not part of $modern"
    Assert ((Invoke-Request $server 'tools/call' @{name='nope'}).error.code -eq -32602) 'unknown tool is a protocol error'
    Assert ((Invoke-Request $server 'tools/call' @{name='list_runtimes';arguments=@(1)}).error.code -eq -32602) 'non-object arguments are a protocol error'
    Assert ((Invoke-Request $server 'tools/list' @{cursor='x'}).error.code -eq -32602) 'unknown cursor'

    foreach ($line in '{"jsonrpc":"2.0","method":"notifications/unknown"}','{"jsonrpc":"2.0","method":"tools/list"}',
        '{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":"none"}}','{"jsonrpc":"2.0","method":"notifications/cancelled"}',
        '{"jsonrpc":"2.0","id":5,"result":{}}','') { Send-Line $server $line }
    Assert ($null -eq (Read-Message $server 300)) 'notifications, stray responses and blank lines get no reply'

    $id=Send-Request $server 'subscriptions/listen' @{notifications=@{toolsListChanged=$true}}
    $reply=Read-Message $server
    Assert ($reply.method -ceq 'notifications/subscriptions/acknowledged' -and $reply.params._meta["${prefix}subscriptionId"] -eq $id -and !$reply.params.notifications.Count) 'subscription is acknowledged without unsupported types'

    $tools=(Invoke-Request $server 'tools/list').result.tools
    Assert ($tools.Count -eq 14 -and !@($tools | Where-Object {
        $_.name -cnotmatch '\A[a-z_]{1,64}\z' -or $_.inputSchema.type -cne 'object' -or $_.inputSchema.additionalProperties -ne $false -or
        !$_.annotations.readOnlyHint -or $_.annotations.openWorldHint -or $_.description.Length -gt 1000 }).Count) '14 tools with closed schemas and read-only annotations'
    Assert (!@($tools | Where-Object { $_.inputSchema.properties.project -and $_.description -cnotmatch "READS THE USER'S PROJECT" }).Count) 'tools that read a project say so'
    Assert (@($tools | Where-Object { $_.name -cmatch 'installed_model' -and $_.description -cmatch "^READS THIS PC'S MODEL FOLDERS" }).Count -eq 2) 'tools that read model folders say so'

    $server.Process.StandardInput.Close()
    $reply=Read-Message $server
    Assert ($reply.id -eq $id -and $reply.result._meta["${prefix}subscriptionId"] -eq $id) 'closing stdin ends the subscription cleanly'
    Assert ($server.Process.WaitForExit(5000) -and $server.Process.ExitCode -eq 0 -and !$server.Errors.Result) 'closing stdin exits 0 with an empty log'
}

function Test-Legacy {
    foreach ($case in @(@('2025-11-25','2025-11-25'),@('2025-06-18','2025-06-18'),@('2024-11-05','2025-11-25'))) {
        $server=Start-Server "$bin/lait-mcp.exe"
        $reply=Invoke-Request $server 'initialize' @{protocolVersion=$case[0];capabilities=@{};clientInfo=@{name='test';version='1'}} -Legacy
        if ($reply.result.protocolVersion -cne $case[1] -or $reply.result.serverInfo.name -cne 'local-ai-toolkit' -or !$reply.result.instructions) { throw "Wrong handshake for $($case[0])" }
        if ($case[0] -cne '2025-11-25') { $null=Stop-Server $server }
        else { $kept=$server }
    }
    Assert $true 'initialize negotiates 2025-11-25 and 2025-06-18, and offers the latest otherwise'
    Send-Line $kept '{"jsonrpc":"2.0","method":"notifications/initialized"}'
    $reply=Invoke-Request $kept 'tools/list' -Legacy
    Assert ($reply.result.tools.Count -eq 14 -and !$reply.result.Contains('resultType') -and !$reply.result.Contains('ttlMs')) 'earlier clients get results in their own format'
    $result=Invoke-Tool $kept 'read_skill_guide' -Legacy
    Assert (!$result.isError -and !$result.Contains('resultType')) 'earlier clients can call tools'
    Assert ((Invoke-Request $kept 'ping' -Legacy).result.Count -eq 0) 'ping after initialization'
    Assert ((Stop-Server $kept) -eq 0) 'earlier client shutdown'
}

function Test-Templates($Server) {
    # The decoy lait.ps1 returns the exact arguments it received.
    $path='C:\work\two words & $(calc) `;'
    $cases=@(
        ,@('recommend_approach',@{goal='chat';provider='LM Studio'},@('recommend','--goal','chat','--provider','LM Studio'))
        ,@('get_setup_steps',@{goal='demo'},@('setup','--goal','demo','--json'))
        ,@('list_runtimes',@{},@('runtime','list','--json'))
        ,@('find_models',@{task='chat';memory='8GB';provider='Windows ML';architecture='arm64';offline=$true},
            @('models','search','--task','chat','--memory','8GB','--provider','Windows ML','--architecture','arm64','--offline'))
        ,@('find_models',@{offline=$false},@('models','search'))
        ,@('describe_model',@{model='minilm'},@('models','info','--model','minilm'))
        ,@('describe_model',@{model='minilm';compare_with='phi-4-mini'},@('compare','--model','minilm','--other','phi-4-mini'))
        ,@('list_model_files',@{},@('models','list','--json'))
        ,@('verify_model_file',@{model='minilm';path=$path},@('models','verify','--model','minilm','--path',$path,'--json'))
        ,@('list_installed_models',@{},@('models','installed','--inspect','--json'))
        ,@('use_installed_model',@{id='lm-studio:maker/two words & $(calc)/a.gguf'},@('models','use','--id','lm-studio:maker/two words & $(calc)/a.gguf','--json'))
        ,@('inspect_project',@{project=$path},@('analyze','--project',$path,'--inspect-project','--json'))
        ,@('plan_feature',@{capability='search'},@('plan','search','--project','unused','--json'))
        ,@('plan_feature',@{capability='search';project=$path},@('plan','search','--project',$path,'--inspect-project','--json'))
        ,@('preview_starter',@{capability='search';framework='foundry';destination=$path},@('new','search','--framework','foundry','--destination',$path))
        ,@('preview_integration',@{capability='search';project=$path},@('add','search','--project',$path,'--integrate','--plan','--json'))
        ,@('preview_integration',@{capability='chat';project=$path;provider='foundry'},@('add','chat','--project',$path,'--integrate','--provider','foundry','--plan','--json'))
        ,@('preview_integration',@{capability='search';project=$path;undo=$true},@('add','search','--project',$path,'--integrate','--undo','--plan','--json'))
    )
    foreach ($case in $cases) {
        $result=Invoke-Tool $Server $case[0] $case[1]
        $sent=ConvertFrom-Json -InputObject $result.content[0].text -AsHashtable
        if ($result.isError -or (ConvertTo-Json -Compress $sent.args) -cne (ConvertTo-Json -Compress $case[2])) { throw "Wrong command for $($case[0]): $($result.content[0].text)" }
        # Listing models needs --inspect. No other tool may use it, and none may show folder paths.
        $grants=@($sent.args -match '(?i)^-+(apply|run-?local|run-?benchmark|run-?tests|write-?packages|expected-?plan|inspect|inspect-?markers|show-?paths)$')
        if ($grants.Count -and !($case[0] -ceq 'list_installed_models' -and "$grants" -ceq '--inspect')) { throw "Grant in $($case[0])" }
    }
    Assert $true "$($cases.Count) calls produce exactly the reviewed read-only commands"
    $tools=(Invoke-Request $Server 'tools/list').result.tools
    Assert (!@($tools.name | Where-Object { $_ -cne 'read_skill_guide' -and $_ -cnotin $cases.ForEach({ $_[0] }) }).Count) 'every command tool is covered'
    $tools
}

function Test-Injection($Server,$Tools) {
    Remove-Item -LiteralPath "$fixture/calls.txt" -ErrorAction SilentlyContinue
    $values='--apply','-Apply',' --run-local',([char]0x2013+'Apply'),([char]0x2014+'apply'),([char]0x2015+'apply'),"x`n--apply","x`r--apply","x`0","x$([char]0x2028)y",'',' ',('a' * 1025)
    $count=0
    foreach ($tool in $Tools) {
        $valid=@{}
        foreach ($name in $tool.inputSchema.required) { $valid[$name]=if ($name -in 'project','path') { 'C:\work\app' } elseif ($name -eq 'id') { 'ollama:a:b' } else { 'search' } }
        foreach ($name in $tool.inputSchema.properties.Keys) {
            foreach ($value in $values + 7 + $null) {
                $arguments=$valid.Clone(); $arguments[$name]=$value
                $result=Invoke-Tool $Server $tool.name $arguments
                if (!$result.isError) { throw "Accepted an unsafe $name in $($tool.name)" }
                $count++
            }
        }
        foreach ($name in $tool.inputSchema.required) {
            $arguments=$valid.Clone(); $arguments.Remove($name)
            if (!(Invoke-Tool $Server $tool.name $arguments).isError) { throw "Missing $name accepted" }
        }
        foreach ($name in 'apply','--apply','args','flags') {
            $arguments=$valid.Clone(); $arguments[$name]=$true
            if (!(Invoke-Tool $Server $tool.name $arguments).isError) { throw "Extra argument accepted by $($tool.name)" }
            $count++
        }
    }
    foreach ($path in 'app','.\app','C:app','\app','\\server\share\app','//server/share/app','\\?\C:\app','C:\app\..\other','C:\..','C:\app:stream','C:\a|b') {
        if (!(Invoke-Tool $Server 'inspect_project' @{project=$path}).isError) { throw "Accepted $path" }
        $count++
    }
    foreach ($id in 'a:b','other-folder:a.gguf','ollama:','C:\models\a.gguf','lm-studio:a\b.gguf') {
        if (!(Invoke-Tool $Server 'use_installed_model' @{id=$id}).isError) { throw "Accepted ID $id" }
        $count++
    }
    foreach ($name in '../local-ai-toolkit','local-ai-toolkit/../../LICENSE','local-ai-toolkit\SKILL','C:/x','local-ai-toolkit/NOTICE') {
        if (!(Invoke-Tool $Server 'read_skill_guide' @{guide=$name}).isError) { throw "Accepted guide $name" }
        $count++
    }
    $reply=Send-Raw $Server "{""jsonrpc"":""2.0"",""id"":""dup"",""method"":""tools/call"",""params"":{""name"":""get_setup_steps"",""arguments"":{""goal"":""demo"",""goal"":""demo""},""_meta"":$(ConvertTo-Json -Compress $meta)}}"
    Assert ($reply.result.isError) 'duplicate argument is refused'
    Assert (!(Test-Path -LiteralPath "$fixture/calls.txt")) "$count injected or invalid values refused before any command starts"
}

function Test-Limits($Server) {
    $result=Invoke-Tool $Server 'recommend_approach' @{goal='fail'}
    Assert ($result.isError -and $result.content[0].text -cmatch 'decoy problem') 'command failure becomes a tool error with its message'
    Assert ((Invoke-Tool $Server 'get_setup_steps' @{goal='text'}).isError) 'unexpected output from a JSON command is an error'
    $result=Invoke-Tool $Server 'recommend_approach' @{goal='flood'}
    Assert ($result.isError -and $result.content[0].text -cmatch 'exceeded' -and $result.content[0].text.Length -lt 200) 'oversized output is stopped, not returned'
    Assert (!(Invoke-Tool $Server 'recommend_approach' @{goal='noisy'}).isError) 'large error output does not block a command'

    $slow=Send-Request $Server 'tools/call' @{name='recommend_approach';arguments=@{goal='sleep';provider='one'}}
    $ids=Get-Sleeper 'one'
    $reply=Invoke-Request $Server 'server/discover'
    Assert ($null -ne $reply.result) 'other requests are answered while a tool runs'
    $duplicate=Send-Raw $Server "{""jsonrpc"":""2.0"",""id"":$slow,""method"":""tools/list"",""params"":{""_meta"":$(ConvertTo-Json -Compress $meta)}}"
    Assert ($duplicate.error.code -eq -32600) 'request ID already in use'
    Send-Line $Server "{""jsonrpc"":""2.0"",""method"":""notifications/cancelled"",""params"":{""requestId"":""$slow""}}"
    Assert (@(Get-Process -Id $ids -ErrorAction SilentlyContinue).Count -eq 2) 'a string ID does not cancel the same numeric ID'
    Send-Line $Server "{""jsonrpc"":""2.0"",""method"":""notifications/cancelled"",""params"":{""requestId"":$slow}}"
    Assert (Wait-Until { !(Get-Process -Id $ids -ErrorAction SilentlyContinue) }) 'cancellation stops the command and what it started'
    Assert ($null -eq (Read-Message $Server 500)) 'a cancelled request gets no reply'

    $sent=1..6 | ForEach-Object { Send-Request $Server 'tools/call' @{name='recommend_approach';arguments=@{goal="case$([char](64+$_))"}} }
    $seen=@{}
    foreach ($id in $sent) { $reply=Read-Message $Server; $seen[[int]$reply.id]=(ConvertFrom-Json $reply.result.content[0].text).args[2] }
    Assert (!@(0..5 | Where-Object { $seen[[int]$sent[$_]] -cne "case$([char](65+$_))" }).Count) 'six concurrent calls each get their own answer'
}

function Test-Shutdown([string]$Exe) {
    $server=Start-Server $Exe @{LAIT_MCP_TIMEOUT_SECONDS='3'}
    $result=Invoke-Tool $server 'recommend_approach' @{goal='sleep';provider='two'}
    Assert ($result.isError -and $result.content[0].text -cmatch '3 seconds') 'a slow command times out'
    $ids=Get-Sleeper 'two'
    Assert (Wait-Until { !(Get-Process -Id $ids -ErrorAction SilentlyContinue) }) 'timeout stops the command and what it started'
    $null=Stop-Server $server

    foreach ($case in 'close','kill') {
        $server=Start-Server $Exe
        $null=Send-Request $server 'tools/call' @{name='recommend_approach';arguments=@{goal='sleep';provider=$case}}
        $ids=Get-Sleeper $case
        if ($case -eq 'close') { Assert ((Stop-Server $server) -eq 0) 'closing stdin during a call exits 0' }
        else { $server.Process.Kill() }
        Assert (Wait-Until { !(Get-Process -Id $ids -ErrorAction SilentlyContinue) }) "no process is left after the server stops ($case)"
    }

    $server=Start-Server $Exe
    1..40 | ForEach-Object { $null=Send-Request $server 'tools/call' @{name='recommend_approach';arguments=@{goal='sleep';provider="many$_"}} }
    $busy=1..8 | ForEach-Object { Read-Message $server }
    Assert (@($busy | Where-Object { $_.result.isError -and $_.result.content[0].text -cmatch 'Too many' }).Count -eq 8) 'more than 32 active requests are refused'
    Assert ((Stop-Server $server) -eq 0) 'shutdown with a full queue'

    $server=Start-Server $Exe @{LAIT_MCP_TIMEOUT_SECONDS='0'}
    Assert ($server.Process.WaitForExit(5000) -and $server.Process.ExitCode -eq 1) 'invalid timeout setting is refused'
    Rename-Item -LiteralPath "$fixture/lait.ps1" 'moved.ps1'
    $server=Start-Server $Exe
    Assert ($server.Process.WaitForExit(5000) -and $server.Process.ExitCode -eq 1 -and !$server.Process.StandardOutput.ReadToEnd() -and
        $server.Errors.Result -cmatch '\Alait-mcp: expected lait\.ps1' -and $server.Errors.Result -cnotmatch '[A-Za-z]:\\') 'missing checkout fails closed without a private path'
}

function Test-Toolkit {
    # The real toolkit, against a project folder with a non-ASCII name.
    $project="$work/Café 日本 app"
    $null=New-Item -ItemType Directory -Path $project
    Set-Content -LiteralPath "$project/Reader.csproj" -Value '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><TargetFramework>net11.0</TargetFramework></PropertyGroup></Project>'
    Set-Content -LiteralPath "$project/Program.cs" -Value '// unchanged'
    Set-Content -LiteralPath "$work/lait.ps1" -Value "Set-Content '$work/decoy.txt' bad"
    $project=(Resolve-Path -LiteralPath $project).Path
    $before=Get-Snapshot $work
    $checkout=Split-Path $PSScriptRoot
    $status=(git -C $checkout status --porcelain --untracked-files=all) -join "`n"
    $server=Start-Server "$bin/lait-mcp.exe"

    $result=Invoke-Tool $server 'list_model_files'
    Assert (!$result.isError -and $result.structuredContent.schema -ceq 'lait-models-1' -and $result.structuredContent.assets.Count -eq 5 -and
        (ConvertFrom-Json $result.content[0].text).assets.Count -eq 5) 'model files as structured and text content'
    Assert ((Invoke-Tool $server 'list_runtimes').structuredContent.routes.Count -gt 3) 'runtimes'
    Assert ((Invoke-Tool $server 'get_setup_steps' @{goal='demo'}).structuredContent.steps.Count -gt 1) 'setup steps'
    Assert ((Invoke-Tool $server 'recommend_approach' @{goal='chat'}).content[0].text -cmatch 'Foundry Local') 'recommendation'
    Assert ((Invoke-Tool $server 'find_models' @{task='search'}).content[0].text -cmatch '(?m)^minilm \|') 'model search'
    Assert ((Invoke-Tool $server 'describe_model' @{model='minilm'}).content[0].text -cmatch 'License:') 'model details'
    Assert ((Invoke-Tool $server 'describe_model' @{model='qwen2.5-0.5b';compare_with='minilm'}).content[0].text -cmatch 'Different tasks') 'model comparison'
    Assert ((Invoke-Tool $server 'describe_model' @{model='absent'}).isError) 'unknown model is a tool error'
    $result=Invoke-Tool $server 'verify_model_file' @{model='minilm';path="$project\Program.cs"}
    Assert ($result.isError -and $result.structuredContent.status -ceq 'size_mismatch') 'wrong model file is reported with its status'
    Assert ((Invoke-Tool $server 'plan_feature' @{capability='search'}).structuredContent.inspected -eq $false) 'general plan reads no project'
    Assert ((Invoke-Tool $server 'plan_feature' @{capability='search';project=$project}).structuredContent.inspected -eq $true) 'project plan'
    Assert ((Invoke-Tool $server 'inspect_project' @{project=$project}).content[0].text -cmatch 'net11\.0') 'project inspection'
    Assert ((Invoke-Tool $server 'inspect_project' @{project="$project missing"}).isError) 'missing project is a tool error'
    Assert ((Invoke-Tool $server 'preview_starter' @{capability='search';framework='dotnet';destination="$work\New".Replace('/','\')}).content[0].text -cmatch '^Dry run') 'starter preview'
    $result=Invoke-Tool $server 'preview_integration' @{capability='search';project=$project}
    Assert (!$result.isError -and $result.structuredContent.change.operation -ceq 'create' -and
        $result.structuredContent.change.adapterPath.StartsWith($project,[StringComparison]::Ordinal)) 'integration preview keeps a non-ASCII path intact'
    Assert ((Invoke-Tool $server 'preview_integration' @{capability='search';project=$project;undo=$true}).isError) 'undo preview without an adapter is a tool error'
    $guides=[regex]::Matches((Invoke-Tool $server 'read_skill_guide').content[0].text,'(?m)^([a-z0-9/-]+): \S')
    foreach ($guide in $guides) { if ((Invoke-Tool $server 'read_skill_guide' @{guide=$guide.Groups[1].Value}).isError) { throw 'Unreadable guide' } }
    Assert ($guides.Count -ge 9) "$($guides.Count) skill guides"
    Assert ((Get-Snapshot $work) -ceq $before) 'project folder, contents and timestamps unchanged after every tool'
    Assert (((git -C $checkout status --porcelain --untracked-files=all) -join "`n") -ceq $status) 'checkout unchanged after every tool'

    $null=New-Item -ItemType Directory -Path "$project/LaitSearch"
    Copy-Item -LiteralPath "$checkout/src/SearchAdapter/LocalSearch.cs" -Destination "$project/LaitSearch"
    $before=Get-Snapshot $work
    $result=Invoke-Tool $server 'preview_integration' @{capability='search';project=$project;undo=$true}
    Assert ($result.structuredContent.change.operation -ceq 'remove') 'undo preview'
    Assert ((Get-Snapshot $work) -ceq $before) 'undo preview changes nothing'
    Assert ((Stop-Server $server) -eq 0) 'toolkit shutdown'

    # Made-up models in a made-up home folder. The real model folders are never read.
    $models="$work/person/.lmstudio/models/maker/Tiny"
    $null=New-Item -ItemType Directory -Path $models -Force
    $data=[byte[]]::new(5000); [Text.Encoding]::ASCII.GetBytes("GGUF`u{3}").CopyTo($data,0)
    [IO.File]::WriteAllBytes("$models/Café tiny.gguf",$data)
    $before=Get-Snapshot "$work/person/.lmstudio"
    $server=Start-Server "$bin/lait-mcp.exe" @{USERPROFILE="$work\person";OLLAMA_MODELS="$work\none";HF_HOME="$work\none";HF_HUB_CACHE="$work\none";HUGGINGFACE_HUB_CACHE="$work\none";LLAMA_CACHE="$work\none"}
    $result=Invoke-Tool $server 'list_installed_models'
    $id='lm-studio:maker/Tiny/Café tiny.gguf'
    Assert (!$result.isError -and $result.structuredContent.models.Count -eq 1 -and $result.structuredContent.models[0].id -ceq $id) 'installed models, including a non-ASCII name'
    Assert ($result.content[0].text -cnotmatch 'person|[A-Za-z]:\\') 'installed models come without folder paths'
    $result=Invoke-Tool $server 'use_installed_model' @{id=$id}
    Assert ($result.structuredContent.status -ceq 'local_server' -and $result.structuredContent.csharp -cmatch '1234' -and $result.content[0].text -cnotmatch 'person') 'steps and code for an installed model'
    $result=Invoke-Tool $server 'use_installed_model' @{id='ollama:absent:1b'}
    Assert ($result.isError -and $result.structuredContent.status -ceq 'not_found') 'unknown installed model is a tool error'
    Assert ((Get-Snapshot "$work/person/.lmstudio") -ceq $before) 'model folder unchanged'
    Assert ((Stop-Server $server) -eq 0) 'installed models shutdown'
}

$null=New-Item -ItemType Directory -Path $work,"$fixture/mcp/bin/Release/$Framework" -Force
try {
    Copy-Item "$bin/lait-mcp.*" -Destination "$fixture/mcp/bin/Release/$Framework"
    Copy-Item "$PSScriptRoot/invoke.ps1" -Destination "$fixture/mcp"
    $null=New-Item -ItemType Directory -Path "$fixture/plugins/local-ai-toolkit/skills/local-ai-toolkit/references" -Force
    Set-Content -LiteralPath "$fixture/plugins/local-ai-toolkit/skills/local-ai-toolkit/SKILL.md" -Value '# Guide'
    Set-Content -LiteralPath "$fixture/lait.ps1" -Value @'
Add-Content -LiteralPath "$PSScriptRoot/calls.txt" -Value 'call'
switch ($args[2]) {
    'fail' { [Console]::Error.WriteLine('FAILED: decoy problem'); exit 1 }
    'text' { 'not json'; exit 0 }
    'flood' { 'x' * 300000; Start-Sleep 60; exit 0 }
    'noisy' { [Console]::Error.Write('e' * 300000); 'done'; exit 0 }
    'sleep' {
        $child=Start-Process "$PSHOME/pwsh.exe" -ArgumentList '-NoProfile','-Command','Start-Sleep 60' -NoNewWindow -PassThru
        Set-Content -LiteralPath "$PSScriptRoot/$($args[4]).pid" -Value $PID,$child.Id
        Start-Sleep 60
    }
}
[ordered]@{schema='decoy';command='decoy';args=$args} | ConvertTo-Json -Compress
exit 0
'@
    $exe="$fixture/mcp/bin/Release/$Framework/lait-mcp.exe"
    Test-Protocol
    Test-Legacy
    $server=Start-Server $exe
    $lines=@(Test-Templates $server)
    $lines | Where-Object { $_ -is [string] }
    Test-Injection $server @($lines | Where-Object { $_ -isnot [string] })
    Test-Limits $server
    Assert ((Stop-Server $server) -eq 0) 'decoy shutdown'
    Test-Shutdown $exe
    Test-Toolkit
    'MCP server checks passed.'
} finally {
    foreach ($server in $servers) {
        if (!$server.Process.HasExited) { $server.Process.Kill($true); $server.Process.WaitForExit() }
        $server.Process.Dispose()
    }
    foreach ($path in $fixture,$work) {
        # A process that was just stopped can hold its files for a moment.
        for ($n=0; (Test-Path -LiteralPath $path) -and $n -lt 20; $n++) {
            Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $path) { Start-Sleep -Milliseconds 250 }
        }
    }
}
