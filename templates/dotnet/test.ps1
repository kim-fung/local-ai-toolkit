#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
& "$PSScriptRoot/build.ps1"
foreach ($goal in 'chat','vision','search','knowledge') {
    dotnet "$PSScriptRoot/bin/Desk.dll" $goal smoke
    if ($LASTEXITCODE) { throw "Failed: $goal" }
}
if ([IO.File]::ReadAllText("$PSScriptRoot/capability.txt").Trim() -eq 'search') {
    $queries = [ordered]@{
        'box' = '[A] Returns go in the blue box.'
        'two' = '[B] Printing is on level two.'
        "  OX`t BLu  " = '[A] Returns go in the blue box.'
        'printing returns' = 'No match.'
    }
    foreach ($query in $queries.Keys) {
        $result = & "$PSScriptRoot/run.ps1" -Query $query
        if ($result.Count -ne 2 -or $result[-1] -cne "Sample (no inference): $($queries[$query])") { throw "Failed search: $query" }
    }
    $blank = & "$PSHOME/pwsh" -NoProfile -NonInteractive -File "$PSScriptRoot/run.ps1" -Query '  ' 2>&1
    if (!$LASTEXITCODE -or !($blank -match 'Enter some text')) { throw 'Expected blank search rejection' }
    'PASS: search queries and blank input'
}
# Do not propagate the expected negative fixture's status to the calling shell.
exit 0
