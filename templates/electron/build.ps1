#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
foreach ($file in 'main.cjs','preload.cjs','desk.cjs','test.cjs','renderer.js') {
    node --check "$PSScriptRoot/$file"
    if ($LASTEXITCODE) { throw "Invalid source: $file" }
}
foreach ($file in 'index.html','style.css') {
    if (![IO.File]::ReadAllText("$PSScriptRoot/$file").Trim()) { throw "Empty source: $file" }
}
if ([IO.File]::ReadAllText("$PSScriptRoot/capability.txt").Trim() -cnotin 'chat','search') { throw 'Unsupported capability.' }
'PASS: Electron sources checked only. No install, packaging or desktop launch.'
