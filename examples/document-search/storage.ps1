# Both launchers and both test suites must agree on the authoritative catalog.
function Get-DocumentBase {
    $temp=if ($IsWindows) {$env:TEMP} else {[IO.Path]::GetTempPath()}
    if (!$temp -or ![IO.Path]::IsPathFullyQualified($temp)) {throw 'Require an absolute local temporary directory'}
    Resolve-AssetRoot ([IO.Path]::Combine($temp,'windows-local-ai'))
}
