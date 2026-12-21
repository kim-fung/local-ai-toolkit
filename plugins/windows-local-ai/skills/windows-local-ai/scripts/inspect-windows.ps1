#requires -Version 7.0
<#
Only pass -Inspect after consent. If declined or unknown, ask for non-identifying
details from Settings > System > About, Device Manager > Driver, and the target
app's runtime and OCR language checks. Never infer placement from these hints.
#>
param([switch]$Inspect)

if (!$Inspect) {
    '{"status":"not-requested"}'
    return
}

$ErrorActionPreference = 'Stop'
$WarningPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'

# Emit only fixed family labels. Even printable device names may embed asset IDs.
function Format-Device([string]$Name, [string]$Driver) {
    $label = switch -Regex ($Name.Trim()) {
        '^AMD EPYC\b'                   { 'AMD EPYC'; break }
        '^AMD Ryzen\b'                  { 'AMD Ryzen'; break }
        '^AMD Radeon'                   { 'AMD Radeon'; break }
        '^NVIDIA GeForce\b'             { 'NVIDIA GeForce'; break }
        '^NVIDIA RTX\b'                 { 'NVIDIA RTX'; break }
        '^Intel(?:\(R\))? Core'         { 'Intel Core'; break }
        '^Intel(?:\(R\))? Xeon'         { 'Intel Xeon'; break }
        '^Intel(?:\(R\))? Arc'          { 'Intel Arc'; break }
        '^Intel(?:\(R\))? AI Boost'     { 'Intel AI Boost'; break }
        '^(?:Qualcomm )?Snapdragon'     { 'Snapdragon'; break }
        '^Qualcomm.*Hexagon'            { 'Qualcomm Hexagon'; break }
        '^Microsoft (Hyper-V|Remote Display)' { 'Virtual display'; break }
        default                          { 'unknown' }
    }
    if ($Driver -notmatch '\A[0-9]{1,6}(\.[0-9]{1,6}){1,3}\z') { $Driver = 'unknown' }
    @{ name = $label; driverVersion = $Driver }
}

$report = [ordered]@{
    status = 'inspected'
    osBuild = 'unknown'
    osArchitecture = 'unknown'
    processArchitecture = 'unknown'
    visibleMemoryMiB = 'unknown'
    cpu = @(Format-Device)
    gpu = @(Format-Device)
    npu = @(Format-Device)
    desktopRuntimeVersions = @('unknown')
    ocrResources = 'unknown'
    ocrReadiness = 'unknown'
    placement = 'unknown'
}

if ($IsWindows) {
    $report.osBuild = [Environment]::OSVersion.Version.Build
    $report.osArchitecture = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    $report.processArchitecture = [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()

    # Independent sources: denied access leaves only that hint unknown.
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -Property TotalVisibleMemorySize
        if ($os.TotalVisibleMemorySize -gt 0) {
            $report.visibleMemoryMiB = [math]::Floor($os.TotalVisibleMemorySize / 1024)
        }
    } catch {}
    try {
        $cpu = @(Get-CimInstance -ClassName Win32_Processor -Property Name |
            ForEach-Object { Format-Device $_.Name })
        if ($cpu.Count) { $report.cpu = $cpu }
    } catch {}
    try {
        $gpu = @(Get-CimInstance -ClassName Win32_VideoController -Property Name,DriverVersion |
            ForEach-Object { Format-Device $_.Name $_.DriverVersion })
        if ($gpu.Count) { $report.gpu = $gpu }
    } catch {}
    try {
        $npu = @(Get-CimInstance -ClassName Win32_PnPSignedDriver -Property DeviceName,DriverVersion `
            -Filter "DeviceClass = 'ComputeAccelerator' OR DeviceClass = 'NeuralProcessor'" |
            Where-Object DeviceName -Match '\b(NPU|Neural Processing Unit|Neural Processor|AI Boost|Hexagon)\b' |
            ForEach-Object { Format-Device $_.DeviceName $_.DriverVersion })
        if ($npu.Count) { $report.npu = $npu }
    } catch {}

    # Standard process-view directories only. Neither hint proves app availability.
    try {
        $root = [Environment]::GetFolderPath('ProgramFiles')
        if ($root -match '^[A-Za-z]:\\') {
            $versions = @(Get-ChildItem -LiteralPath "$root\dotnet\shared\Microsoft.WindowsDesktop.App" -Directory -Name |
                Where-Object { $_ -match '\A[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,5}\z' })
            if ($versions.Count) { $report.desktopRuntimeVersions = $versions }
        }
    } catch {}
    try {
        $windows = [Environment]::GetFolderPath('Windows')
        if ($windows -match '^[A-Za-z]:\\' -and (Get-ChildItem -LiteralPath "$windows\OCR" -Depth 1 -File -Filter '*.orp')) {
            $report.ocrResources = 'observed'
        }
    } catch {}
}

$report | ConvertTo-Json -Depth 4 -Compress
