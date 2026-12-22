#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/build.ps1"
foreach ($goal in 'chat','vision','search','knowledge') {
    dotnet "$PSScriptRoot/bin/Desk.dll" $goal smoke
    if ($LASTEXITCODE) { throw "Failed: $goal" }
}
