#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$arch = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
$exe = "$PSScriptRoot/bin/Release/net11.0/win-$arch/Desk.exe"
if (!(Test-Path -LiteralPath $exe)) { throw 'Build first: ./build.ps1' }
$words = @($args)
if (!$words.Count -or ($words.Count -eq 1 -and $words[0] -eq '-RunLocal')) { $words = @('sample') }
elseif ($words.Count -eq 1 -and $words[0] -eq '-Smoke') { $words = @('smoke') }
& $exe @words
exit $LASTEXITCODE
