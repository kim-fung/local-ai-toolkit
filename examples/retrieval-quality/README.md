# Offline retrieval quality

**Experiment.** See [all examples](../README.md).

**Neither export qualified.** Both hybrids ranked 57 of 64 answerable questions first. They also returned a notice for 14 (FP32) and 13 (Compact) of 16 unsupported details. The calibrated margin removed the last missing-center false accept on each export, while leaving every threshold-only hybrid error on unsupported details intact.

From the checkout root in Windows x64 PowerShell 7:

The default suite runs `test.ps1` without switches to verify only the opt-in boundary. The following additional commands require local compilation approval.

```powershell
pwsh -NoProfile -File examples/retrieval-quality/test.ps1 -RunLocal
pwsh -NoProfile -File examples/retrieval-quality/run.ps1 -RunLocal
```

Both use the [cached compiler and runtime](../ort-runtime.ps1) (SDK 11.0.101, .NET 11.0.1 and pinned DLLs). The first checks opt-in, splits, tie ordering, metrics and calibration without opening any model. The second requires AVX2 and the existing `minilm.onnx`, `minilm-avx2.onnx` and `vocab.txt` under `$env:TEMP/local-ai-toolkit/models`. It verifies originals and temporary copies against the [manifest](../pretrained/assets.json), compiles the shared [encoder](../pretrained/Retrieval.cs) with this example, requests CPU execution and rebuilds the in-memory index per export. No downloads, user corpus, persisted index or interactive inputs. Exit 2 indicates a block such as missing opt-in. A completed trial exits 0 even when quality fails. The local compiler emitted CS1701 for the runtime assembly references; both trials completed.

## Held-out measurements

[Protocol](PROTOCOL.md) and [fixtures](Fixtures.cs) were frozen before inference. Ten centers × 32 tasks = 320 notices. Training selected 75% semantic + 25% lexical for both hybrids. Calibration chose the thresholds and margins below. Evaluation used 16 separate intents, 64 answerable rows and 32 rejection cases. The lexical baseline is identical across exports.

| Scorer | Hits @1 / @3 / @5 of 64 | MRR | Wrong target if always returned |
|---|---:|---:|---:|
| Lexical | 4 / 8 / 16 | .16242 | 60 |
| FP32 semantic | 57 / 62 / 64 | .93490 | 7 |
| Compact semantic | 58 / 62 / 64 | .94193 | 6 |
| FP32 hybrid | 57 / 60 / 64 | .92891 | 7 |
| Compact hybrid | 57 / 60 / 62 | .92708 | 7 |

Always returning yields 100% coverage, 32 false accepts, zero false rejects and precision equal to hits@1 divided by 96. Every gated row below had zero accepted wrong targets on answerable queries. FA counts split unsupported / ambiguous (16 each); FR counts rejected answerable queries. Precision is undefined (`NaN`) when coverage is zero.

| Scorer | Threshold | Margin | Correct | FA | FR | Precision | Coverage |
|---|---:|---:|---:|---:|---:|---:|---:|
| Lexical | .50 | 0 | 0 | 3 / 0 | 64 | 0% | 3.12% |
| Lexical | 0 | .160 | 0 | 0 / 0 | 64 | — | 0% |
| FP32 semantic | .70 | 0 | 33 | 3 / 1 | 31 | 89.19% | 38.54% |
| FP32 semantic | .70 | .005 | 33 | 3 / 0 | 31 | 91.67% | 37.50% |
| Compact semantic | .70 | 0 | 29 | 4 / 1 | 35 | 85.29% | 35.42% |
| Compact semantic | .70 | .005 | 29 | 4 / 0 | 35 | 87.88% | 34.38% |
| FP32 hybrid | .55 | 0 | 46 | 14 / 1 | 18 | 75.41% | 63.54% |
| FP32 hybrid | .55 | .005 | 46 | 14 / 0 | 18 | 76.67% | 62.50% |
| Compact hybrid | .55 | 0 | 44 | 13 / 1 | 20 | 75.86% | 60.42% |
| Compact hybrid | .55 | .005 | 44 | 13 / 0 | 20 | 77.19% | 59.38% |

The primary hybrids cleared 40% coverage but missed 90% precision and the two-false-accept cap. Both accepted `violin-hard`: a rental counter cannot answer a price question. FP32 also accepted `mirror-hard` (height); Compact abstained. For `tools-0` (returning borrowed rakes), FP32 hybrid ranked firewood first and the target fifth; Compact ranked boot cleaning first and the target sixth. Both rejected the query. The CLI lists every ranking miss with score and gap, plus each policy's error IDs and outcomes.

The four center substitutions per task are correlated. This small synthetic English sample stresses repeated notices, exact center matching and topic overlap. A missing center always requires clarification by design. Scores do not establish performance on independent real questions or justify switching exports. Keep this holdout for reporting; use fresh intents for future tuning and validation.
