# How easily can a drawing change MobileNetV2’s first choice?

Run 15 synthetic images twice each, offline. The lab accepts no photos. It uses the [shared drawings and classifier](../pretrained/Vision.cs) and the [protocol frozen before scoring](PROTOCOL.md).

## Run from the repository root

```powershell
# No model needed for the preprocessing and transform tests.
pwsh -NoProfile -File examples/vision-robustness/run.ps1 -RunLocal -SelfTest

# Use only the two pinned Vision files from the existing pack.
$assets = Join-Path $env:TEMP 'windows-local-ai/models'
pwsh -NoProfile -File examples/vision-robustness/run.ps1 -RunLocal -Directory $assets
```

The runner verifies both files before and after copying. It compiles into a unique ignored `.work-*` directory here, removed on normal exit and handled failures. A forcibly interrupted run may leave local copies; keep this directory out of sync and distribution. Exit 2 indicates a blocked prerequisite or missing opt-in, 1 a failed check or execution error, 0 completed checks. Read the stress result separately. Each row shows five zero-based class IDs in order; `rank` starts at one and `changed` compares the first ID with the clean winner.

## Observed on Windows x64, ORT 1.28.3, CPU requested

Both clean drawings ranked first. Modified drawings retained a target **8/10 at top one and 10/10 at top five**. All 15 pairs met the repeatability checks. Entries below give first choice and best target rank.

| Input | Clock | Tennis ball |
|---|---|---|
| Clean | wall clock (1) | tennis ball (1) |
| Red/blue swapped | wall clock (1) | **ping-pong ball (2)** |
| Right and down 8 px | wall clock (1) | tennis ball (1) |
| Left 32 px | wall clock (1) | tennis ball (1) |
| Black center | analog clock (1) | **digital clock (2)** |
| Noise ±24 | wall clock (1) | tennis ball (1) |

The two first-place misses had winning softmax weights of 61.7457% and 25.9482% respectively. A valid byte count cannot detect swapped channels. The clock changed class under occlusion but both clock IDs were accepted in advance.

Unscored controls produced park bench for stripes (31.7063%), nematode for gray (1.6315%) and bubble for random pixels (8.5028%). None reached the 50% inspection flag. All still produced labels: this classifier has no rejection step. These correlated variants of two drawings and one noise seed cannot establish accuracy on photos, confidence calibration, or robustness to other changes. CPU placement was not traced. The shared compiler emitted CS1701 (System.Runtime 8 vs 11); both modes ran successfully on this host.
