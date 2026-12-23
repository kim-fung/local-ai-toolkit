#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$check = "$PSScriptRoot/check-docs.ps1"
$fixture = @{
    'docs/start.md' = @'
# Start
[here](#start) [up](../Guide%20One.md?view=1#hello-world-1)
![image](./images/a\(1\).png) [folder](images/) [root](/Guide%20One.md)
[reference][target] [external](https://example.invalid/never)

[target]: <../Guide One.md#hello-world>

\[escaped](missing.md) `[literal](missing.md)` `` ` [span](missing.md) ``
````text
```
[example](missing.md)
# Pretend
````
~~~
[example](missing.md)
~~~
'@
    'Guide One.md' = "# Hello **World**!`n## Hello World"
    'docs/images/a(1).png' = ''
}
$summary = & $check -Snapshot $fixture
if ($summary -notmatch '^Checked 6 local') { throw "Unexpected coverage: $summary" }

$cases = @{
    '[broken](../absent.md)' = 'missing target ../absent.md'
    '[wrong case](../guide%20One.md)' = 'missing target ../guide%20One.md'
    '[outside](../../Guide%20One.md)' = 'missing target ../../Guide%20One.md'
    '[bad](#pretend)' = 'missing heading #pretend'
    '[bad](../Guide%20One.md#hello-world-2)' = 'missing heading ../Guide%20One.md#hello-world-2'
    '![bad](images/gone.png)' = 'missing target images/gone.png'
    '\\[real](missing.md)' = 'missing target missing.md'
    "[bad][id]`n`n[id]: gone.md" = 'missing target gone.md'
}
foreach ($case in $cases.Keys) {
    $copy = $fixture.Clone()
    $copy['docs/start.md'] += "`n`n$case"
    try { $null = & $check -Snapshot $copy }
    catch {
        if (!$_.Exception.Message.Contains($cases[$case]) -or $_.Exception.Message -notmatch 'docs/start.md:\d+:') { throw }
        continue
    }
    throw "Missed broken link: $case"
}
$index = @{ 'examples/README.md'='[one](one/README.md)'; 'examples/one/README.md'='# One'; 'examples/shared.ps1'='' }
$null = & $check -Snapshot $index
foreach ($text in '# None', "[one](one/README.md)`n[again](one/README.md)") {
    $index['examples/README.md'] = $text
    try { $null = & $check -Snapshot $index; $missed = $true }
    catch { $missed = $false; if (!$_.Exception.Message.Contains('link one/README.md exactly once')) { throw } }
    if ($missed) { throw "Missed example index problem: $text" }
}
$signals = @{
    'old.md' = 'Checked 2000-01-01. Windows App SDK 1.0.0 stable.'
    'other.md' = 'Documentation snapshot: 2000-01-02. Windows App SDK 2.0.0 stable.'
    'undated.md' = 'Windows App SDK 3.0.0 stable.'
    'invalid.md' = 'Checked 2026-02-29. Windows App SDK 4.0.0 stable.'
}
$messages = (& $check -Snapshot $signals 3>&1) -join "`n"
foreach ($expected in 'Review SDK date: old.md', 'Conflicting stable SDK versions', '2.0.0 in other.md',
        'Undated stable SDK claim: undated.md','3.0.0 in undated.md','Invalid SDK date: invalid.md','4.0.0 in invalid.md') {
    if (!$messages.Contains($expected)) { throw "Missing warning: $expected" }
}
'Markdown fixtures passed: local links, code, escapes, broken targets and headings, SDK warnings.'
