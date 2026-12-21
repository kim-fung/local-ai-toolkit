#requires -Version 7.0
param([switch]$Inspect)
$ErrorActionPreference = 'Stop'
$probe = Join-Path $PSScriptRoot '../plugins/windows-local-ai/skills/windows-local-ai/scripts/inspect-windows.ps1'

function Assert-Inventory($condition, $message) {
    if (!$condition) { throw "Inventory assertion failed: $message" }
}

function Read-Report($lines) {
    Assert-Inventory (@($lines).Count -eq 1) 'expected only one JSON line'
    $report = $lines | ConvertFrom-Json -AsHashtable
    $fields = 'status','osBuild','osArchitecture','processArchitecture','visibleMemoryMiB','cpu','gpu','npu','desktopRuntimeVersions','ocrResources','ocrReadiness','placement'
    Assert-Inventory (!(Compare-Object $fields @($report.Keys))) 'unexpected report fields'
    Assert-Inventory ($report.status -eq 'inspected' -and $report.placement -eq 'unknown' -and $report.ocrReadiness -eq 'unknown') 'inventory cannot establish execution or readiness'
    Assert-Inventory ($report.ocrResources -in 'observed','unknown') 'invalid OCR hint'
    Assert-Inventory ($report.visibleMemoryMiB -match '^(unknown|[1-9]\d*)$') 'invalid memory hint'
    Assert-Inventory ($report.desktopRuntimeVersions -is [array] -and $report.desktopRuntimeVersions.Count) 'expected runtime array'
    foreach ($field in 'cpu','gpu','npu') {
        Assert-Inventory ($report[$field] -is [array] -and $report[$field].Count) 'expected device array'
        foreach ($device in $report[$field]) {
            Assert-Inventory (!(Compare-Object @('name','driverVersion') @($device.Keys))) 'unexpected device fields'
            Assert-Inventory ($device.name -match '\A[A-Za-z0-9 ()+.,@®™_-]{1,120}\z') 'invalid model name'
            Assert-Inventory ($device.driverVersion -match '^(unknown|\d+(\.\d+){1,3})$') 'invalid driver hint'
        }
    }
    foreach ($version in $report.desktopRuntimeVersions) {
        Assert-Inventory ($version -match '^(unknown|\d+\.\d+\.\d+)$') 'invalid runtime hint'
    }
    Assert-Inventory ($lines -notmatch 'private-canary|[\\/:]\\|[A-F0-9]{8}-[A-F0-9]{4}-|S-1-5-') 'sensitive output'
    return $report
}

function Test-PartialSources {
    function Get-CimInstance($ClassName) {
        switch ($ClassName) {
            Win32_OperatingSystem { @{ TotalVisibleMemorySize = 4194304 } }
            Win32_Processor { @{ Name = 'AMD EPYC 7763 private-canary'; ProcessorId = 'private-canary' } }
            Win32_VideoController { @{ Name = 'NVIDIA GeForce RTX 3060 ASSET-KIM-27491'; DriverVersion = 'private-canary' } }
            Win32_PnPSignedDriver {
                [pscustomobject]@{ DeviceName = 'Compute only'; DriverVersion = '1.0' }
                [pscustomobject]@{ DeviceName = 'Intel AI Boost NPU private-canary'; DriverVersion = '2.3' }
            }
        }
    }
    function Get-ChildItem($LiteralPath) {
        if ($LiteralPath -like '*\OCR') { 'private-canary.orp' }
        else { '10.0.1'; 'private-canary' }
    }
    $report = Read-Report (& $probe -Inspect *>&1)
    Assert-Inventory ($report.visibleMemoryMiB -eq 4096 -and $report.cpu[0].name -ceq 'AMD EPYC') 'CPU family only'
    Assert-Inventory ($report.gpu[0].name -ceq 'NVIDIA GeForce' -and $report.gpu[0].driverVersion -eq 'unknown') 'GPU family only'
    Assert-Inventory ($report.npu.Count -eq 1 -and $report.npu[0].name -ceq 'Intel AI Boost' -and $report.npu[0].driverVersion -eq '2.3') 'NPU family only'
    Assert-Inventory ($report.desktopRuntimeVersions[0] -eq '10.0.1' -and $report.ocrResources -eq 'observed') 'resource hints'
}

function Test-NoConsent {
    $calls = [Collections.Generic.List[string]]::new()
    function Get-CimInstance { $calls.Add('CIM'); throw 'unexpected query' }
    function Get-ChildItem { $calls.Add('directory'); throw 'unexpected enumeration' }
    $default = & $probe *>&1
    Assert-Inventory ($calls.Count -eq 0 -and $default -ceq '{"status":"not-requested"}') 'default must not probe'
}

function Test-DeniedSources {
    $calls = [Collections.Generic.List[string]]::new()
    function Get-CimInstance($ClassName) {
        $calls.Add($ClassName)
        if ($ClassName -eq 'Win32_Processor') {
            return [pscustomobject]@{ Name = 'C:\private-canary'; ProcessorId = 'private-canary' }
        }
        throw 'private-canary'
    }
    function Get-ChildItem { $calls.Add('directory'); throw 'private-canary' }
    $report = Read-Report (& $probe -Inspect *>&1)
    Assert-Inventory ($calls.Count -gt 0 -and $report.visibleMemoryMiB -eq 'unknown') 'denied memory source'
    foreach ($field in 'cpu','gpu','npu') {
        Assert-Inventory ($report[$field][0].name -eq 'unknown') 'unobservable or unsafe device name'
    }
    Assert-Inventory ($report.desktopRuntimeVersions[0] -eq 'unknown' -and $report.ocrResources -eq 'unknown') 'missing directory sources'
}

'TAP version 13'
$target = 'Windows inventory is opt-in and redacted'
if (!(Test-Path -LiteralPath $probe -PathType Leaf)) {
    "not ok 1 - $target"
    '  ---'
    '  message: expected portable inventory script, got missing file'
    '  ...'
    '1..1'
    exit 1
}
Test-NoConsent
$default = & pwsh -NoProfile -NonInteractive -File $probe 2>&1
Assert-Inventory ($LASTEXITCODE -eq 0 -and $default -ceq '{"status":"not-requested"}') 'default process contract'
if ($Inspect) {
    # Mocking CIM does not mock the .NET environment. Gate all opt-in paths.
    if ($IsWindows) {
        Test-DeniedSources
        Test-PartialSources
    }
    $lines = & pwsh -NoProfile -NonInteractive -File $probe -Inspect 2>&1
    Assert-Inventory ($LASTEXITCODE -eq 0) 'inspection exit code'
    $live = Read-Report $lines
    if ($IsWindows) {
        Assert-Inventory ($live.osBuild -eq [Environment]::OSVersion.Version.Build) 'wrong Windows build'
        Assert-Inventory ($live.osArchitecture -eq [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()) 'wrong OS architecture'
        Assert-Inventory ($live.processArchitecture -eq [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()) 'wrong PowerShell process architecture'
    } else {
        Assert-Inventory ($live.osBuild -eq 'unknown' -and $live.visibleMemoryMiB -eq 'unknown') 'non-Windows claims'
    }
    '# Explicit inventory output checked.'
} else { '# Live inventory skipped; use -Inspect only with permission.' }
"ok 1 - $target"
'1..1'
