#Requires -Version 7.0
# Redirected output otherwise uses the OEM code page and corrupts non-ASCII project paths.
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
& "$PSScriptRoot/../lait.ps1" @args
exit $LASTEXITCODE
