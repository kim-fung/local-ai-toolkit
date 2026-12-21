#Requires -Version 7.0
# Parse literal tokens so abbreviated switches cannot grant permission.
$ErrorActionPreference='Stop'
$usage=@'
pwsh -NoProfile -NonInteractive -File ./wlai.ps1 <command> [options]
  help
  install | update | rollback | uninstall  -Project PATH -HostName HOST [-Skill ID] [-Apply]
  doctor                                  -Project PATH -HostName HOST [-Skill ID]
  models list
  models verify vision|search|compact|all  -Directory PATH
  examples list
  examples run vision|search               -Directory PATH [-RunLocal]
  benchmark                               [-RunBenchmark]
  test                                    [-RunTests]
  package                                 -Destination NEW_PATH [-WritePackages]
HOST: OpenCode, Copilot, Claude or Codex. Default skill: windows-local-ai.
Changes and execution default to preview. Built-in fixtures only. No downloads or services.
See docs/cli.md for prerequisites, grants and exit codes.
'@
function Reject-Usage([string]$Reason) {
    [Console]::Error.WriteLine("USAGE: $Reason. See wlai.ps1 help.")
    exit 2
}

try {
    $words=@()
    $i=0
    while ($i -lt $args.Count -and $args[$i] -cmatch '\A[A-Za-z]+\z') {
        $words+=$args[$i++].ToLowerInvariant()
    }
    $command=$words -join ' '
    if (!$args.Count -or $command -eq 'help' -or ($args.Count -eq 1 -and $args[0] -in '--help','-h')) {
        if ($command -eq 'help' -and $i -ne $args.Count) { Reject-Usage 'Unexpected help option' }
        $usage
        exit 0
    }
    $required=@()
    $optional=@()
    $grant=''
    $tasks=@{vision='Vision';search='Retrieval';compact='Compact';all='All'}
    switch ($command) {
        { $_ -in 'install','doctor','update','rollback','uninstall' } {
            $required='Project','HostName'
            $optional=@('Skill')
            if ($_ -ne 'doctor') { $grant='Apply' }
        }
        'models list' {}
        'examples list' {}
        { $_ -in 'models verify vision','models verify search','models verify compact','models verify all' } {
            $required=@('Directory')
        }
        { $_ -in 'examples run vision','examples run search' } {
            $required=@('Directory')
            $grant='RunLocal'
        }
        'benchmark' { $grant='RunBenchmark' }
        'test' { $grant='RunTests' }
        'package' { $required=@('Destination'); $grant='WritePackages' }
        default { Reject-Usage 'Unknown or incomplete command' }
    }
    $options=@{}
    while ($i -lt $args.Count) {
        $token=$args[$i++]
        if ($token -cnotmatch '\A-([A-Za-z]+)\z') { Reject-Usage 'Expected a named option' }
        $key=$Matches[1]
        if ($options.ContainsKey($key)) { Reject-Usage "Duplicate -$key" }
        if ($key -eq $grant) { $options[$key]=$true; continue }
        if ($key -notin ($required+$optional)) { Reject-Usage "Unsupported option -$key" }
        if ($i -ge $args.Count -or $args[$i] -match '\A\s*(?:-|\z)|[\r\n]') { Reject-Usage "Missing value for -$key" }
        $options[$key]=$args[$i++]
    }
    foreach ($key in $required) {
        if (!$options.ContainsKey($key)) { Reject-Usage "Required: -$key" }
    }

    # Scripts may throw, exit explicitly, or return normally without setting a status.
    $global:LASTEXITCODE=0
    if ($required -contains 'Project') {
        if ($options.HostName -notin 'OpenCode','Copilot','Claude','Codex') { Reject-Usage 'Unknown host' }
        & "$PSScriptRoot/tools/manage-project.ps1" -Action $command @options
        exit $LASTEXITCODE
    }
    if ($command -eq 'examples list') {
        'vision: MobileNetV2 classification on generated images'
        'search: MiniLM retrieval on built-in text'
        exit 0
    }
    if ($words[0] -eq 'models' -or $options.Directory -or $options.Destination) {
        . "$PSScriptRoot/examples/pretrained/assets.ps1"
    }
    if ($command -eq 'models list') {
        foreach ($item in Read-AssetPlan) {
            $label=if ($item.task -eq 'Retrieval') { 'search' } else { $item.task.ToLowerInvariant() }
            "$label | $($item.name) | $($item.bytes) bytes | SHA256 $($item.sha256) | $($item.terms)"
        }
        'Compact also requires vocab.txt from search.'
        exit 0
    }
    if ($options.Directory) {
        $directory=Resolve-AssetRoot $options.Directory
        $task=$tasks[$words[2]]
        $assets=@(Select-Assets $task)
        if ($words[0] -eq 'models') {
            foreach ($item in $assets) { Assert-Asset $item (Join-Path $directory $item.name) }
            "PASS: verified $($assets.Count) files for $task in $directory"
            exit 0
        }
        $plan="run $task locally with built-in fixtures and temporary compilation; requires $($assets.name -join ', ') in $directory"
    } elseif ($command -eq 'package') {
        $destination=Resolve-AssetRoot $options.Destination
        if (Test-Path -LiteralPath $destination) { throw 'Destination already exists' }
        $plan="build committed packages and checksums in $destination"
    } elseif ($command -eq 'test') {
        $plan='run tools/test-all.ps1 -SkipExamples with temporary fixtures and packages'
    } else {
        $plan='compare synthetic performance-lab samples using temporary JSON files'
    }
    if (!$options[$grant]) {
        "Dry run: $plan. Repeat with -$grant to proceed."
        exit 0
    }

    switch ($words[0]) {
        'examples' {
            & "$PSScriptRoot/examples/pretrained/run.ps1" -Task $task -Directory $directory -RunLocal
            exit $LASTEXITCODE
        }
        'benchmark' {
            $lab="$PSScriptRoot/examples/performance-lab"
            $path=Join-Path ([IO.Path]::GetTempPath()) "windows-local-ai/wlai-$([guid]::NewGuid()).json"
            [IO.Directory]::CreateDirectory((Split-Path $path)) | Out-Null
            try {
                & "$lab/fixture.ps1" | ConvertTo-Json | Set-Content -LiteralPath $path
                & "$lab/compare.ps1" -Path $path
                exit $LASTEXITCODE
            } finally { Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
        }
        'test' { & "$PSScriptRoot/tools/test-all.ps1" -SkipExamples }
        'package' { & "$PSScriptRoot/tools/package-all.ps1" -Destination $destination }
    }
    exit $LASTEXITCODE
} catch {
    [Console]::Error.WriteLine("FAILED: $($_.Exception.Message)")
    exit 1
}
