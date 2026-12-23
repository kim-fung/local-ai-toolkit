#Requires -Version 7.4
# Read the Git index, never the contents of model files or user data.
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$false
$repo=Split-Path $PSScriptRoot
function Read-Git {
    # Suppress native diagnostics, which may include absolute paths or local filenames.
    $rows=@(git -C $repo -c core.quotePath=false @args 2>&1)
    if ($LASTEXITCODE -or ($rows | Where-Object { $_ -is [Management.Automation.ErrorRecord] })) {
        throw 'Git could not validate the index. Check the checkout and stage any changed ignore rules.'
    }
    $rows
}
$top=Read-Git rev-parse --show-toplevel
if (!$top -or [IO.Path]::GetFullPath($top) -ne [IO.Path]::GetFullPath($repo)) {
    throw 'Run this check from a complete Git checkout.'
}
$paths=@(Read-Git ls-files --cached)
if (!$paths.Count) { throw 'Cannot check an empty Git index.' }
if ($paths -match '^"') { throw 'Review quoted filenames before packaging.' }
# Git reads per-directory rules from disk. Do not use unstaged rules to certify the index.
Read-Git diff --no-ext-diff --no-textconv --quiet -- ':(glob)**/.gitignore'
$folders=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
foreach ($path in $paths) {
    $dir=$path
    while ($dir.Contains('/')) {
        $dir=$dir.Substring(0,$dir.LastIndexOf('/'))
        if (!$folders.Add($dir)) { break }
    }
}
foreach ($dir in @('') + @($folders)) {
    $rule=if ($dir) { "$dir/.gitignore" } else { '.gitignore' }
    if ($rule -cnotin $paths -and (Test-Path -LiteralPath (Join-Path $repo $rule))) {
        throw 'Untracked ignore rules affect indexed paths. Review and stage the intended rules.'
    }
}
$ignored=@(Read-Git ls-files --cached --ignored --exclude-per-directory=.gitignore)
if ($ignored.Count) { throw "Tracked ignored files: $($ignored.Count). Review git ls-files -ci --exclude-per-directory=.gitignore and unstage unintended files." }
# Also cover newly added directories and files even if an ignore rule is missing.
$local='(^|/)(bin|obj|node_modules|__pycache__|\.local|\.local-deps|\.assets|\.local-ai-toolkit|\.[^/]+-local-ai)/|^dist/'
$files='\.(onnx(\.data)?|gguf|safetensors|nupkg|whl|dll|exe|bin|pfx|pem|key|log|zip|partial)$|(^|/)\.partial-|(^|/)\.env(?!\.example$)(\.|$)'
$rejected=@($paths | Where-Object { $_ -match $local -or $_ -match $files })
if ($rejected.Count) { throw "Generated or local-only files: $($rejected.Count). Review the index and keep these files outside source control." }
"PASS: $($paths.Count) indexed paths; no tracked ignored files or known build, cache or model artifacts."
