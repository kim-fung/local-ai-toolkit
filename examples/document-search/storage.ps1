# Both launchers and both test suites must agree on the authoritative catalog.
function Get-ModelHint([string]$Model) {
    $location='Windows: neural document runs and Stage use only $env:TEMP/local-ai-toolkit/models (not TMP or a custom folder).'
    $doctor='pwsh -NoProfile -File ./examples/artifact-doctor/run.ps1 -Task'
    switch ($Model) {
        'FP32' {return "$location With read permission verify FP32: $doctor Retrieval -RunLocal"}
        'Compact' {return "$location With read permission verify Compact: $doctor Compact -RunLocal"}
        'Lexical' {return "$location Lexical needs no model files. Preview -Model FP32 or -Model Compact for verification steps."}
        default {return "$location With read permission choose one:`nFP32: $doctor Retrieval -RunLocal`nCompact: $doctor Compact -RunLocal`nBoth exports: $doctor Compare -RunLocal"}
    }
}

function Get-StorageError($Record) {
    # Keep explicit guard messages, never filesystem exception text or invocation details.
    if ($Record.Exception.GetType() -eq [System.Management.Automation.RuntimeException] -and
        $Record.FullyQualifiedErrorId -ceq $Record.Exception.Message) {return $Record.Exception.Message}
    'Local operation failed; check storage, permissions and exclusive leases'
}

function Get-DocumentBase {
    $temp=if ($IsWindows) {$env:TEMP} else {[IO.Path]::GetTempPath()}
    if (!$temp -or ![IO.Path]::IsPathFullyQualified($temp)) {throw 'Require an absolute local temporary directory'}
    Resolve-AssetRoot ([IO.Path]::Combine($temp,'local-ai-toolkit'))
}
