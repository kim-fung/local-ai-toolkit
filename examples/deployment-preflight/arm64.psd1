@{
    Model = 'SampleReader-1'
    UseApproved = $true
    RedistributionApproved = $true
    Delivery = 'bundled'
    RequiresNetwork = $false
    Target = 'win-arm64'
    Runtime = 'ReaderCPU-2'
    Assets = @('reader.onnx', 'reader.data', 'tokenizer.json', 'config.json', 'NOTICE', 'win-arm64/ReaderCPU-2.dll')
    AppReadAllowed = $true
    Quantization = 'int8-qdq'
    Opset = 17
    FreeMiB = 768
    OfflineRollbackTested = $true
    FileMiB = 640
    PeakMiB = 1408
    Fallback = 'manual'
}
