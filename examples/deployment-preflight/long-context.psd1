@{
    Model = 'SampleReader-1'
    UseApproved = $true
    RedistributionApproved = $true
    Delivery = 'bundled'
    RequiresNetwork = $false
    Target = 'win-x64'
    Runtime = 'ReaderCPU-2'
    Assets = @('reader.onnx', 'reader.data', 'tokenizer.json', 'config.json', 'NOTICE', 'win-x64/ReaderCPU-2.dll')
    AppReadAllowed = $true
    Quantization = 'int8-qdq'
    Opset = 18
    FreeMiB = 960
    OfflineRollbackTested = $true
    FileMiB = 640
    PeakMiB = 3072
    Fallback = 'manual'
}
