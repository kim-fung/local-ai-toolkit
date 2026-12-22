#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
# Compile directly against installed reference assemblies. No MSBuild or restore.
$sdk = dotnet --list-sdks | Where-Object { $_ -match '^\d+\.\d+\.\d+ \[' } | Select-Object -Last 1
if ($sdk -notmatch '^((\d+)\.\d+\.\d+) \[(.+)\]$' -or [int]$Matches[2] -lt 9) { throw 'Requires a stable .NET SDK 9 or newer.' }
$version, $major, $root = $Matches[1], $Matches[2], $Matches[3]
$pack = Get-ChildItem -LiteralPath "$(Split-Path $root)/packs/Microsoft.NETCore.App.Ref" -Directory |
    Where-Object Name -Match "^$major\.0\.\d+$" | Sort-Object { [version]$_.Name } | Select-Object -Last 1
if (!$pack) { throw 'Missing matching .NET reference pack.' }
$refs = Get-ChildItem -LiteralPath "$pack/ref/net$major.0" -Filter '*.dll' | ForEach-Object { "/reference:$($_.FullName)" }
$out = [IO.Directory]::CreateDirectory("$PSScriptRoot/bin").FullName
$stamp = "$out/Desk.source.sha256"
# A failed or interrupted compiler run must not retain the previous approval.
[IO.File]::Delete($stamp)
$sourceHash = (Get-FileHash -LiteralPath "$PSScriptRoot/Program.cs" -Algorithm SHA256).Hash
dotnet "$root/$version/Roslyn/bincore/csc.dll" /nologo /noconfig /nostdlib /nullable:enable /warnaserror /target:exe "/out:$out/Desk.dll" @refs "$PSScriptRoot/Program.cs"
if ($LASTEXITCODE) { throw 'Compilation failed.' }
@{runtimeOptions=@{tfm="net$major.0"; framework=@{name='Microsoft.NETCore.App'; version="$major.0.0"}}} |
    ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/Desk.runtimeconfig.json"
if ((Get-FileHash -LiteralPath "$PSScriptRoot/Program.cs" -Algorithm SHA256).Hash -cne $sourceHash) {
    throw 'Program.cs changed during compilation. Review and rebuild.'
}
$assemblyHash = (Get-FileHash -LiteralPath "$out/Desk.dll" -Algorithm SHA256).Hash
[IO.File]::WriteAllText($stamp, "$sourceHash $assemblyHash")
"Built bin/Desk.dll with SDK $version (no restore)."
