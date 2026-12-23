#Requires -Version 7.4
# Exercise the Git index in a throwaway checkout without commits or network access.
$ErrorActionPreference='Stop'
$work=Join-Path ([IO.Path]::GetTempPath()) "local-ai-toolkit/tree-$([guid]::NewGuid())"
$check=Join-Path $work 'tools/check-source-tree.ps1'
function Git-Local {
    git -C $work -c core.autocrlf=false @args
    if ($LASTEXITCODE) { throw 'Fixture Git operation failed.' }
}
function Write-Input($Name,$Text) {
    $path=Join-Path $work $Name
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    [IO.File]::WriteAllText($path,$Text)
}
function Expect-Failure($Reason) {
    $output=@()
    try {
        & $check *>&1 | ForEach-Object { $output+=$_ }
        throw 'Accepted a prohibited input.'
    } catch {
        if ($output.Count -or $_.Exception.Message.Contains('hidden-sample')) { throw 'Unexpected output in failed source check.' }
        if (!$_.Exception.Message.StartsWith($Reason)) { throw }
    }
}
function Expect-Rejection($Name,$Reason) {
    Write-Input $Name 'synthetic input'
    Git-Local add --force -- $Name
    Expect-Failure $Reason
    Git-Local rm --quiet --cached --force -- $Name
}
if ($env:GIT_DIR -or $env:GIT_WORK_TREE -or $env:GIT_INDEX_FILE) { throw 'Use a normal shell without a Git directory or index override.' }
$null=New-Item -Type Directory -Path $work
try {
    Git-Local init --quiet --template=
    Write-Input '.gitattributes' "* text eol=lf`n"
    Write-Input '.gitignore' "*.scratch`n"
    Write-Input 'examples/demo/.gitignore' "temporary/`n"
    Write-Input 'examples/demo/model.onnx.md' 'guide'
    Write-Input 'examples/demo/local file.ps1' 'sample'
    Write-Input '.agents/plugins/marketplace.json' '{}'
    Write-Input '.claude-plugin/marketplace.json' '{}'
    Write-Input '.github/plugin/marketplace.json' '{}'
    Write-Input 'plugins/example/skills/feature/SKILL.md' '# Example'
    Git-Local add --force -- .
    if (@(Git-Local ls-files).Count -ne 9) { throw 'Incomplete positive fixture.' }
    Copy-Item -LiteralPath "$PSScriptRoot/check-source-tree.ps1" -Destination (New-Item -Type Directory -Path "$work/tools").FullName
    & $check | Out-Null
    Write-Input '.gitignore' ''
    Expect-Failure 'Git could not validate'
    Write-Input '.gitignore' "*.scratch`n"
    Write-Input 'examples/.gitignore' 'hidden-sample'
    Expect-Failure 'Untracked ignore rules'
    [IO.File]::Delete("$work/examples/.gitignore")
    try {
        $env:GIT_INDEX_FILE="$work/hidden-sample.index"
        Write-Input 'hidden-sample.index' 'invalid synthetic index'
        Expect-Failure 'Git could not validate'
    } finally { Remove-Item Env:GIT_INDEX_FILE }
    Expect-Rejection 'hidden-sample.scratch' 'Tracked ignored files'
    Expect-Rejection 'examples/demo/temporary/hidden-sample.txt' 'Tracked ignored files'
    foreach ($path in 'hidden-sample.ONNX','models/hidden-sample.onnx.data','hidden-sample.gguf','nested/.env.local',
        'examples/demo/.local/hidden-sample.txt','obj/hidden-sample.cs','hidden-sample.nupkg','hidden-sample.safetensors',
        'nested/.previous-local-ai/hidden-sample.txt','.local-ai-toolkit/hidden-sample.txt',
        'hidden-sample.PARTIAL','models/.Partial-hidden-sample') {
        Expect-Rejection $path 'Generated or local-only files'
    }
    & $check | Out-Null
    'PASS: catalogs and guides allowed; 14 staged artifacts, two ignore-rule mismatches and unreadable index rejected.'
} finally { Remove-Item -LiteralPath $work -Recurse -Force }
