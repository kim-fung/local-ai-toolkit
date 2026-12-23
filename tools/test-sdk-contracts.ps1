#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$check = "$PSScriptRoot/check-sdk-contracts.ps1"
$guides = 'plugins/local-ai-toolkit/skills/local-ai-toolkit/references'
$foundry = "$guides/foundry-local.md"
$ml = "$guides/windows-ml.md"
$ai = "$guides/windows-ai-apis.md"
$bindings = 'tools/test-windows-bindings.ps1'
$notes = 'docs/maintainers/binding-checks.md'
$fixture = @{}
foreach ($path in $foundry,$ml,$ai,$bindings,$notes) {
    $fixture[$path] = Get-Content -LiteralPath "$root/$path" -Raw
}
$null = & $check -Snapshot $fixture
$control = $fixture.Clone()
$control[$ml] = "Unrelated editorial change.`n" + $control[$ml].Replace('session.Run(run, feeds,', "session.Run(run,`n    feeds,")
$control[$bindings] = $control[$bindings].Replace('$ml = ', "# `$ml = 'ignored'`n`$ml=")
$null = & $check -Snapshot $control

# Change only the first occurrence so another valid reference cannot hide drift.
$winLine = [regex]::Match($fixture[$bindings], '(?m)^\$win = [^\r\n]+').Value
if (!$winLine) { throw 'Stale Windows SDK pin fixture' }
$cases = @(
    @($foundry,'2.5.0 release','2.5.1 release','source'),
    @($foundry,'releases/tag/v2.5.0','releases/tag/main','source'),
    @($foundry,'src/Session.cs','src/ChatSession.cs','source'),
    @($foundry,'pin the SDK to 2.2.1','pin the SDK to 2.5.0','evidence'),
    @($foundry,'compilation unverified','compilation confirmed','evidence'),
    @($foundry,'GetModelVariantAsync(approvedId, ct)','GetModelVariantAsync(approvedId)','inline'),
    @($foundry,'names, reportProgress, ct','reportProgress, ct','inline'),
    @($foundry,'ProcessStreamingRequestAsync(request, ct)','ProcessStreamingRequestAsync(request)','streaming'),
    @($foundry,'turn.FinalResponse','turn.finalResponse','streaming'),
    @($foundry,'?pivots=programming-language-csharp','?pivots=programming-language-python','source'),
    @($foundry,'using var owned = delta;', 'var owned = delta;', 'streaming'),
    @($foundry,'part.Type != TextItemType.Default','part.Type == TextItemType.Default','streaming'),
    @($foundry,'previewDelta(fragment);','previewDelta(draft.ToString());','streaming'),
    @($foundry,'IsNullOrWhiteSpace(note)','IsNullOrEmpty(note)','streaming'),
    @($foundry,'IsNullOrWhiteSpace(summary)','IsNullOrEmpty(summary)','streaming'),
    @($ml,'MachineLearning 2.6.93','MachineLearning 2.6.94','source'),
    @($ml,'MachineLearning/2.6.93','MachineLearning/2.5.96','source'),
    @($ml,'mapped to ORT 1.30.1','mapped to ORT 1.28.3','source'),
    @($ml,'blob/v1.30.1','blob/main','source'),
    @($ml,'cached 2.5.96','cached 2.6.93','evidence'),
    @($ml,'session.Run(run, feeds','session.Run(feeds, run','score'),
    @($ml,'get-started-onnx-winui','get-started','source'),
    @($ml,'row.Length != labelCount','row.Length < labelCount','score'),
    @($ml,'score <= float.MaxValue','true','score'),
    @($ml,'GetDefault().RegisterCertifiedAsync','GetDefault().EnsureAndRegisterCertifiedAsync','inline'),
    @($ml,'ExecutionProviderCatalog.GetDefault()','ExecutionProviderCatalog.Other()','inline'),
    @($bindings,'static async Task Initialize()', 'static async Task Other()', 'evidence'),
    @($ml,'AppendExecutionProvider(env, npus','AppendExecutionProvider(npus','provider'),
    @($ml,'npus.Length > 1','npus.Length > 2','provider'),
    @($ml,'npus.Length == 0','npus.Length < 0','provider'),
    @($ml,'OrtHardwareDeviceType.NPU','OrtHardwareDeviceType.GPU','provider'),
    @($ml,'Score(candidate, pixels, labelCount: labels.Length);','OtherScore(candidate, pixels, labelCount: labels.Length);','provider'),
    @($ml,'Score(candidate, pixels, labelCount: labels.Length);','other.Score(candidate, pixels, labelCount: labels.Length);','provider'),
    @($foundry,'FinishReason.Stop','FinishReason.Stopped','streaming'),
    @($ai,'2026-12-21','2026-12-22','evidence'),
    @($ai,'2.7.2 stable','2.7.0 stable','source'),
    @($ai,'?pivots=stable','?pivots=experimental','source'),
    @($ai,'cached AI 2.7.0','cached AI 2.7.2','evidence'),
    @($ai,'TryCreateFromLanguage(language)','TryCreateFromUserProfileLanguages()','classic OCR'),
    @($ai,'engine.RecognizeAsync(bitmap).AsTask(token)','engine.RecognizeAsync(bitmap)','classic OCR'),
    @($ai,'return string.Join(Environment.NewLine, result.Lines.Select(line => line.Text));','return result.Text;','classic OCR'),
    @($ai,'Environment.NewLine','string.Empty','classic OCR'),
    @($ai,'TextRecognizer.CreateAsync()','TextRecognizer.CreateAsync(device)','modern OCR'),
    @($ai,'TextRecognizer.CreateAsync().AsTask(token)','TextRecognizer.CreateAsync()','modern OCR'),
    @($ai,'RecognizeTextFromImageAsync(input)','RecognizeTextFromImageAsync(bitmap)','modern OCR'),
    @($ai,'RecognizeTextFromImageAsync(input).AsTask(token)','RecognizeTextFromImageAsync(input)','modern OCR'),
    @($ai,"text.Append('\n');",'','modern OCR'),
    @($ai,'TextRecognizer.EnsureReadyAsync()','TextRecognizer.GetReadyState()','inline'),
    @($ai,'```csharp','```text','C# examples'),
    @($bindings,'/2.5.96/','/2.6.93/','pin $ml'),
    @($bindings,'/2.7.0/','/2.7.2/','pin $ai'),
    @($bindings,'/10.0.26100.87/','/10.0.19041.0/','pin $win'),
    @($bindings,'$ml = ',"`$ml = 'replacement'`n# `$ml = ",'pin $ml'),
    @($bindings,'$ai = ','# $ai = ','pin $ai'),
    @($bindings,$winLine,"<# $winLine #>`n`$win = 'replacement'",'pin $win'),
    @($bindings,$winLine,"if (`$false) { $winLine }",'pin $win'),
    @($bindings,$winLine,"$winLine + '/other'",'pin $win'),
    @($bindings,'$packages = ',"`$ML = 'replacement'`n`$packages = ",'pin $ml'),
    @($bindings,'$packages = ',"`$script:ai += '/other'`n`$packages = ",'pin $ai'),
    @($bindings,'$win = ', 'if ($false) { $win = ','syntax'),
    @($notes,'does not verify','verifies','evidence'),
    @($notes,'with CS1701 warnings','with no warnings','evidence'),
    @($notes,'same pins and CS1701 warnings','same pins and no warnings','evidence'),
    @($notes,'seven CS1701 warnings','no warnings','evidence')
)
foreach ($case in $cases) {
    $path,$old,$new,$diagnostic = $case
    $copy = $fixture.Clone()
    $index = $copy[$path].IndexOf($old, [StringComparison]::Ordinal)
    if ($index -lt 0) { throw "Stale mutation in ${path}: $old" }
    $copy[$path] = $copy[$path].Remove($index,$old.Length).Insert($index,$new)
    try { $null = & $check -Snapshot $copy }
    catch {
        if (!$_.Exception.Message.Contains("${path}: ") -or !$_.Exception.Message.Contains($diagnostic)) { throw }
        continue
    }
    throw "Missed SDK drift in ${path}: $old -> $new"
}
"Passed SDK contract controls and $($cases.Count) offline mutations."
