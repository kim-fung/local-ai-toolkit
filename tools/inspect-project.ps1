#Requires -Version 7.0
# Static, opt-in root manifest inspection only. No MSBuild evaluation, imports or scripts.
function Read-ProjectSummary([string]$Project) {
    $root=Get-StarterPath $Project
    $entries=@([IO.Directory]::EnumerateFileSystemEntries($root) | Select-Object -First 513)
    if ($entries.Count -gt 512) { throw 'Too many root entries. Choose one application directory.' }
    $names=@($entries | ForEach-Object { [IO.Path]::GetFileName($_) })
    $choices=@($names -match '^package\.json$|\.csproj$')
    if ($choices.Count -ne 1) { throw 'Choose one project with exactly one root .csproj or package.json.' }
    $name=$choices[0]
    $file=Get-Item -LiteralPath (Join-Path $root $name) -Force
    if ($file.PSIsContainer -or $file.LinkType -or ($file.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) -or
        !$file.Length -or $file.Length -gt 524288) { throw 'Expected an ordinary local manifest up to 512 KiB.' }
    $bytes=[IO.File]::ReadAllBytes($file.FullName)
    $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    $framework='Node.js'; $kind='node'; $target='unknown'; $arch='unknown'; $package='unknown'
    # Reserve the final root entry for the new folder so the same bounded reader can undo it.
    $canAdd=$entries.Count -lt 512; $dependencies=@(); $modernSyntax=$true
    try {
        $raw=[Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xfeff)
        if ($name -ieq 'package.json') {
            $json=ConvertFrom-Json -InputObject $raw -AsHashtable -Depth 32 -ErrorAction Stop
            if ($json -isnot [Collections.IDictionary] -or !$raw.TrimStart().StartsWith('{')) { throw 'Invalid object' }
            foreach ($group in 'dependencies','devDependencies','optionalDependencies','peerDependencies') {
                if ($json.Contains($group)) {
                    if ($json[$group] -isnot [Collections.IDictionary]) { throw 'Invalid dependencies' }
                    $dependencies+=$json[$group].Keys
                }
            }
            if ('electron' -in $dependencies) { $framework='Electron' }
            if ($json.Contains('workspaces')) { $canAdd=$false }
            if ($json.engines.node -is [string] -and $json.engines.node -cmatch '\A[0-9xXv. |<>~=^*-]{1,40}\z') { $target=$json.engines.node }
        } else {
            $kind='dotnet'; $framework='.NET'
            $settings=[Xml.XmlReaderSettings]::new()
            $settings.DtdProcessing=[Xml.DtdProcessing]::Prohibit
            $settings.XmlResolver=$null
            $settings.MaxCharactersInDocument=524288
            $reader=[Xml.XmlReader]::Create([IO.StringReader]::new($raw),$settings)
            $doc=[Xml.XmlDocument]::new()
            $doc.XmlResolver=$null
            try { $doc.Load($reader) } finally { $reader.Dispose() }
            if ($doc.DocumentElement.LocalName -cne 'Project') { throw 'Invalid project' }
            $props=@{}
            foreach ($prop in $doc.SelectNodes('/Project/PropertyGroup/*')) {
                if (!$prop.HasAttribute('Condition') -and !$prop.ParentNode.HasAttribute('Condition')) { $props[$prop.LocalName]=$prop.InnerText.Trim() }
            }
            if ($props.UseWinUI -eq 'true') { $framework='WinUI 3' }
            elseif ($props.UseWPF -eq 'true') { $framework='WPF' }
            elseif ($props.UseWindowsForms -eq 'true') { $framework='WinForms' }
            elseif ($props.UseMaui -eq 'true') { $framework='.NET MAUI' }
            if ($props.TargetFramework -match '\Anet[0-9]+\.\d+(?:-windows[.0-9]*)?\z') { $target=$props.TargetFramework }
            if ($props.RuntimeIdentifier -match '\A(win|linux|osx)-(x64|x86|arm64)\z') { $arch=$props.RuntimeIdentifier }
            elseif ($props.PlatformTarget -in 'AnyCPU','x86','x64','ARM64') { $arch=$props.PlatformTarget }
            if ($props.WindowsPackageType -in 'None','MSIX') { $package=$props.WindowsPackageType }
            $dependencies=@($doc.SelectNodes('//PackageReference') | ForEach-Object { $_.GetAttribute('Include') })
            # Support only the ordinary modern SDK compile glob. Never edit build files.
            $customExclusions=@($doc.SelectNodes('//DefaultItemExcludes') | Where-Object { $_.InnerText.Trim() -cne '$(DefaultItemExcludes);.local/**' })
            $modernSyntax=!$props.LangVersion -or $props.LangVersion -match '^(latest|preview|default|(?:1[2-9]|[2-9]\d+)(\.0)?)$'
            $canAdd=$canAdd -and $doc.DocumentElement.GetAttribute('Sdk') -in 'Microsoft.NET.Sdk','Microsoft.NET.Sdk.Web','Microsoft.NET.Sdk.WindowsDesktop' -and
                $target -match '\Anet(?:[89]|[1-9]\d+)\.' -and !$customExclusions.Count -and !$doc.SelectSingleNode('//Choose|//EnableDefaultCompileItems|//EnableDefaultItems|//Compile|//TargetFrameworks|//Import|//TargetFramework[@Condition]|//PropertyGroup[@Condition]/TargetFramework|//LangVersion[@Condition]|//PropertyGroup[@Condition]/LangVersion') -and
                (!$props.LangVersion -or $props.LangVersion -match '^(latest|preview|default|(?:[89]|[1-9]\d+)(\.0)?)$')
        }
    } catch { throw 'Cannot parse the selected UTF-8 manifest safely. No project code was executed.' }
    $known=[ordered]@{
        'Windows ML'='^Microsoft\.Windows\.AI\.MachineLearning$';'Windows App SDK'='^Microsoft\.WindowsAppSDK(?:\.|$)'
        'Foundry Local'='^(Microsoft\.AI\.Foundry\.Local|foundry-local-sdk|@microsoft/foundry-local-sdk)$'
        'ONNX Runtime'='^(Microsoft\.ML\.OnnxRuntime(?:\.|$)|onnxruntime-(node|web)$)';'Ollama'='^(ollama|ollamasharp)$'
        'Transformers.js'='^@(huggingface|xenova)/transformers$';'llama.cpp'='^(node-llama-cpp|llamasharp)$'
        'OpenAI client (endpoint unknown)'='^(openai|azure\.ai\.openai)$';'Azure AI client'='^azure\.ai\.'
    }
    $providers=@(foreach ($key in $known.Keys) { if ($dependencies -match $known[$key]) { $key } })
    $signals=@('Program.cs','App.xaml','MainWindow.xaml','main.js','main.cjs','index.js','src','tests','test','package-lock.json','packages.lock.json','Directory.Build.props','Directory.Build.targets' | Where-Object { $_ -in $names })
    [pscustomobject]@{Root=$root;ManifestName=$name;Digest=$digest;Framework=$framework;Kind=$kind;Target=$target;Architecture=$arch;Packaging=$package;Providers=$providers;Signals=$signals;CanAdd=$canAdd;ModernSyntax=$modernSyntax}
}

function Show-ProjectSummary($Summary) {
    "Stack: $($Summary.Framework) | target: $($Summary.Target) | architecture: $($Summary.Architecture) | packaging: $($Summary.Packaging)"
    'Dependency hints: '+$(if ($Summary.Providers.Count) {$Summary.Providers -join ', '} else {'no recognized direct references'})
    'Possible entry points and build markers: '+$(if ($Summary.Signals.Count) {$Summary.Signals -join ', '} else {'unknown'})
    'Static root manifest only. Active provider, endpoint, evaluated build settings, hardware and disconnected behavior remain unverified.'
}
