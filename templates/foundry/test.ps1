#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/run.ps1" -Smoke
if ($LASTEXITCODE) { throw 'Checks failed.' }
& "$PSScriptRoot/run.ps1" summarize sample.txt 2>$null
if ($LASTEXITCODE -ne 2) { throw 'Expected a usage error without a model.' }
exit 0
