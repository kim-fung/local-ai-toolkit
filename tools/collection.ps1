# One explicit release allowlist. Never discover extra skills or files by glob.
$PluginId = 'local-ai-toolkit'
$PluginRoot = "plugins/$PluginId"
$LegalFiles = @('LICENSE','NOTICE.md')
$SkillFiles = [ordered]@{
    'local-ai-toolkit' = @(
        'SKILL.md', 'references/selection.md', 'references/integration.md', 'references/proof.md',
        'references/windows-ml.md', 'references/foundry-local.md', 'references/windows-ai-apis.md',
        'scripts/inspect-windows.ps1'
    ) + $LegalFiles
    'local-ai-toolkit-verify' = @('SKILL.md','references/verification.md','scripts/measure-samples.ps1') + $LegalFiles
    'local-ai-toolkit-migrate' = @('SKILL.md','references/migration.md','references/transitions.md') + $LegalFiles
}
$CatalogFiles = @('.github/plugin/marketplace.json','.claude-plugin/marketplace.json','.agents/plugins/marketplace.json')
$PluginFiles = @('plugin.json','.claude-plugin/plugin.json') + $LegalFiles + @(
    foreach ($id in $SkillFiles.Keys) { foreach ($item in $SkillFiles[$id]) { "skills/$id/$item" } }
)
$CatalogPayload = $CatalogFiles + $LegalFiles + @($PluginFiles | ForEach-Object { "$PluginRoot/$_" })

function Assert-LegalFiles([string]$Base, [string]$Folder) {
    foreach ($file in $LegalFiles) {
        $original = Join-Path $Base $file
        $copy = Join-Path $Folder $file
        foreach ($path in $original,$copy) {
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing: $file" }
            if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked legal file: $file" }
        }
        if (![IO.File]::ReadAllText($original).Trim() -or
            (Get-FileHash -LiteralPath $original).Hash -cne (Get-FileHash -LiteralPath $copy).Hash) {
            throw "Legal file mismatch: $copy"
        }
    }
}

function Assert-Payload([string]$Folder, [string[]]$Expected) {
    if (!(Test-Path -LiteralPath $Folder -PathType Container)) { throw "Missing directory: $Folder" }
    if ((Get-Item -Force -LiteralPath $Folder).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked package root' }
    $paths = @(foreach ($item in Get-ChildItem -Force -Recurse -LiteralPath $Folder) {
        $name = [IO.Path]::GetRelativePath($Folder,$item.FullName).Replace('\','/')
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked resource: $name" }
        if ($item.PSIsContainer) {
            if (!($Expected | Where-Object { $_.StartsWith("$name/",[StringComparison]::Ordinal) })) { throw "Unexpected directory: $name" }
        } else { $name }
    })
    foreach ($name in $Expected) { if ($name -cnotin $paths) { throw "Missing: $name" } }
    foreach ($name in $paths) { if ($name -cnotin $Expected) { throw "Unexpected file: $name" } }
}

function Assert-UniqueJsonKeys([Text.Json.JsonElement]$Element, [string]$Label) {
    if ($Element.ValueKind -eq 'Object') {
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($property in $Element.EnumerateObject()) {
            if (!$seen.Add($property.Name)) { throw "Duplicate JSON property in $Label`: $($property.Name)" }
            Assert-UniqueJsonKeys $property.Value $Label
        }
    } elseif ($Element.ValueKind -eq 'Array') {
        foreach ($child in $Element.EnumerateArray()) { Assert-UniqueJsonKeys $child $Label }
    }
}

function Read-Manifest([string]$Base,[string]$Name) {
    $path = Join-Path $Base $Name
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing: $Name" }
    if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked manifest: $Name" }
    # Enumerate decoded names before ConvertFrom-Json collapses repeated keys.
    $json = Get-Content -LiteralPath $path -Raw
    $document = [Text.Json.JsonDocument]::Parse($json, [Text.Json.JsonDocumentOptions]::new())
    try { Assert-UniqueJsonKeys $document.RootElement $Name } finally { $document.Dispose() }
    $record = $json | ConvertFrom-Json -AsHashtable -NoEnumerate
    if ($record -isnot [Collections.IDictionary]) { throw "Expected manifest object: $Name" }
    $record
}

function Assert-Keys($Data,[string[]]$Keys,[string]$Label) {
    if ($Data -isnot [Collections.IDictionary] -or $Data.Count -ne $Keys.Count -or
        @($Data.Keys | Where-Object {$_ -cnotin $Keys}).Count) { throw "Unexpected fields: $Label" }
}

function Assert-Collection([string]$Base) {
    $dir = Join-Path $Base $PluginRoot
    Assert-Payload $dir $PluginFiles
    Assert-LegalFiles $Base $dir
    foreach ($id in $SkillFiles.Keys) { Assert-LegalFiles $Base (Join-Path $dir "skills/$id") }
    $root = Read-Manifest $dir 'plugin.json'
    $claude = Read-Manifest $dir '.claude-plugin/plugin.json'
    $fields = @('name','version','description','author','keywords')
    Assert-Keys $root ($fields + '$schema') 'portable plugin'
    Assert-Keys $claude $fields 'Claude plugin'
    Assert-Keys $root.author @('name') 'author'
    # PowerShell array comparisons filter instead of returning a boolean. Require scalar types first.
    if ($root.'$schema' -isnot [string] -or $root.'$schema' -cne 'https://agent-plugins.org/schemas/1.0.0/plugin.schema.json' -or
        $root.name -isnot [string] -or $root.name -cne $PluginId -or $root.version -isnot [string] -or
        $root.version -cnotmatch '\A(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)-(?:preview|beta)\.[1-9]\d*\z' -or
        $root.author.name -isnot [string] -or $root.author.name -cne 'Local AI Toolkit contributors' -or $root.description -isnot [string] -or
        !$root.description.Trim() -or $root.keywords -isnot [array] -or !$root.keywords.Count -or
        @($root.keywords | Where-Object { $_ -isnot [string] -or !$_.Trim() }).Count) { throw 'Invalid plugin identity' }
    foreach ($field in $fields) {
        if ((ConvertTo-Json -InputObject $root[$field] -Compress) -cne (ConvertTo-Json -InputObject $claude[$field] -Compress)) { throw "Plugin mismatch: $field" }
    }
    foreach ($file in $CatalogFiles) {
        $data = Read-Manifest $Base $file
        if ($data.name -isnot [string] -or $data.name -cne 'local-ai-toolkit-preview' -or $data.plugins -isnot [array] -or $data.plugins.Count -ne 1 -or
            $data.plugins[0].name -isnot [string] -or $data.plugins[0].name -cne $PluginId) { throw "Catalog identity mismatch: $file" }
        $entry = $data.plugins[0]
        if ($file.StartsWith('.agents/')) {
            Assert-Keys $data @('name','interface','plugins') $file
            Assert-Keys $data.interface @('displayName') $file
            Assert-Keys $entry @('name','source','policy','category') $file
            if ($data.interface.displayName -isnot [string] -or $data.interface.displayName -cne 'Local AI Toolkit Preview' -or
                $entry.category -isnot [string] -or $entry.category -cne 'Developer Tools') { throw "Invalid catalog display: $file" }
            Assert-Keys $entry.source @('source','path') $file
            Assert-Keys $entry.policy @('installation','authentication') $file
            if ($entry.source.source -isnot [string] -or $entry.source.path -isnot [string] -or
                $entry.policy.installation -isnot [string] -or $entry.policy.authentication -isnot [string] -or
                $entry.source.source -cne 'local' -or $entry.source.path -cne "./$PluginRoot" -or
                $entry.policy.installation -cne 'AVAILABLE' -or $entry.policy.authentication -cne 'ON_INSTALL') { throw "Catalog source mismatch: $file" }
        } else {
            Assert-Keys $data @('name','owner','plugins') $file
            Assert-Keys $data.owner @('name') $file
            Assert-Keys $entry @('name','description','version','source') $file
            if ($data.owner.name -isnot [string] -or $entry.version -isnot [string] -or
                $entry.description -isnot [string] -or $entry.source -isnot [string] -or
                $data.owner.name -cne $root.author.name -or $entry.version -cne $root.version -or
                $entry.description -cne $root.description -or $entry.source -cne "./$PluginRoot") { throw "Catalog source mismatch: $file" }
        }
    }
}
