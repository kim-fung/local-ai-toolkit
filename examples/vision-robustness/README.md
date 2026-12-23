# How easily can a drawing change MobileNetV2’s first choice?

**Experiment.** See [all examples](../README.md).

Run 15 synthetic images twice each, offline. The lab accepts no photos. It uses the [shared drawings and classifier](../pretrained/Vision.cs) and the [protocol frozen before scoring](PROTOCOL.md).

## Run from the repository root

Use a trusted checkout, Windows x64 PowerShell 7 and the [existing cached runtime prerequisites](../pretrained/README.md#1-check-prerequisites). Scoring requires the approved external Vision pair (`mobilenetv2-12.onnx`, `synset.txt`). No downloads, installs, restore or profiling.

```powershell
# No model needed for the preprocessing and transform tests.
pwsh -NoProfile -File examples/vision-robustness/run.ps1 -RunLocal -SelfTest

# Use only the two pinned Vision files from the existing pack.
$assets = Join-Path $env:TEMP 'local-ai-toolkit/models'
pwsh -NoProfile -File examples/vision-robustness/run.ps1 -RunLocal -Directory $assets
```

Keep `$env:TEMP/local-ai-toolkit` private and writable. The runner requires scratch on a fixed local drive outside the checkout, without links. It compiles and stages files in a unique `vision-robustness-<GUID>` directory there and verifies both assets before and after copying. Normal exit and handled failures remove the directory. Forced interruption may leave copies in scratch.

Exit 2 indicates a blocked prerequisite or missing opt-in, 1 a failed check or execution error, 0 completed checks. Read the stress result separately. Each row shows five zero-based class IDs in order; `rank` starts at one and `changed` compares the first ID with the clean winner.

## Observed on Windows x64, ORT 1.28.3, CPU requested

Both clean drawings ranked first. Modified drawings retained a target **8/10 at top one and 10/10 at top five**. All 15 pairs met the repeatability checks. The [CSV sample](sample.csv) includes the ordered top five IDs for each row. Scores are softmax percentages over all 1,000 classes. Target columns refer to the highest-ranked accepted class; controls have no target.

| Input | First choice | Winner % | Target rank | Target % |
|---|---|---:|---:|---:|
| clock/Clean | wall clock | 52.9973 | 1 | 52.9973 |
| clock/Bgr | wall clock | 55.6450 | 1 | 55.6450 |
| clock/DownRight8 | wall clock | 55.6341 | 1 | 55.6341 |
| clock/Left32 | wall clock | 58.3488 | 1 | 58.3488 |
| clock/BlackSquare | analog clock | 79.5326 | 1 | 79.5326 |
| clock/Noise24 | wall clock | 51.9565 | 1 | 51.9565 |
| ball/Clean | tennis ball | 88.8783 | 1 | 88.8783 |
| ball/Bgr | ping-pong ball | 61.7457 | 2 | 12.9369 |
| ball/DownRight8 | tennis ball | 90.7628 | 1 | 90.7628 |
| ball/Left32 | tennis ball | 81.1228 | 1 | 81.1228 |
| ball/BlackSquare | digital clock | 25.9482 | 2 | 25.2597 |
| ball/Noise24 | tennis ball | 99.7532 | 1 | 99.7532 |
| stripes | park bench | 31.7063 | — | — |
| gray | nematode, nematode worm, roundworm | 1.6315 | — | — |
| random | bubble | 8.5028 | — | — |

Swapping red and blue dropped the tennis ball from 88.8783% to 12.9369%. A valid byte count cannot detect swapped channels. With the black center, digital clock edged out tennis ball by 0.6885 percentage points. The clock drawing changed class under occlusion but both clock IDs were accepted in advance.

No control reached the 50% inspection flag. All still produced labels: this classifier has no rejection step. These correlated variants of two drawings and one noise seed cannot establish accuracy on photos, confidence calibration, or robustness to other changes. CPU placement was not traced. The shared compiler emitted CS1701 (System.Runtime 8 vs 11); both modes ran successfully on this host.
