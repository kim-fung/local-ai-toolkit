# Synthetic worker: deliberately omit worker-side cleanup to exercise the parent.
$ErrorActionPreference='Stop'
if ([Console]::OpenStandardInput().ReadByte() -ne 1) { exit 2 }
$work=$env:EXPLORER_ANSWER_WORK
$leaf=Split-Path -Leaf $work
if ($leaf -notmatch '^run-[a-f0-9-]{36}$' -or (Split-Path -Parent $work) -ne (Join-Path $PSScriptRoot '.local')) { exit 2 }
New-Item -ItemType Directory -Path $work | Out-Null
[IO.File]::WriteAllText((Join-Path $work 'probe.txt'),'synthetic')
[Console]::WriteLine('"'+$leaf+'"')
[Console]::WriteLine('{}')
exit 9
