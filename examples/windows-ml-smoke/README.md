# Offline Windows ML: train a region classifier, check orders and classify swatches

**Experiment.** See [all examples](../README.md).

Developer-only, independent local testing. From the repo root in x64 PowerShell 7 on Windows:

```powershell
./examples/windows-ml-smoke/smoke.ps1            # BLOCKED, exit 2
./examples/windows-ml-smoke/smoke.ps1 -RunLocal  # original Add smoke test
pwsh -NoProfile -File examples/windows-ml-smoke/smoke.ps1 -RunLocal -Train
pwsh -NoProfile -File examples/windows-ml-smoke/smoke.ps1 -RunLocal -Batch '7,3,2,3;1,2,4,1;9,1,3,2'
pwsh -NoProfile -File examples/windows-ml-smoke/test.ps1 -RunLocal  # all modes and failure cases
```

## Train and evaluate a nearest-centroid classifier

Run `-RunLocal -Train` alone. Combining it with `-Batch` or `-Classify` returns 1. Each run generates its data, fits the model in core C# and builds the ONNX bytes in memory. No training library, saved model, external data or extra package is required.

1. `Trained.cs` labels all 64 integer points on a synthetic 0–7 grid. Rows with `y >= 4` belong to NORTH. Below them, columns 0–3 belong to WEST and 4–7 to EAST. Training averages the coordinates in each class.
2. For each learned center `c`, the corresponding column of `W` is `2c` and its bias is `−||c||²`. The graph embeds both as FLOAT initializers. `Gemm(xy,W,B)` produces one score per region in WEST, EAST, NORTH order. The highest score selects the nearest center because adding `||xy||²` to each negative squared distance preserves the ranking. Ties favor the first class.
3. The app checks the loaded ORT version (1.28.3), loads IR 8 / default opset 13, then inspects graph name, model version and the complete input/output names, types and dimensions. The only input is `xy FLOAT[1,2]`; the output is `scores FLOAT[1,3]`. It also requires specific runtime rejections for widths 1 and 3 and for an otherwise identical model declaring IR 99. A version mismatch blocks execution (2); a failed check returns 1.
4. Six fractional points are disjoint from training. C# checks each score by squared distance and each winner against a fixed label. PowerShell independently derives the centers from grid bounds, checks the points, recomputes all 18 scores and checks labels by region. Small binary fractions permit exact equality. For example, `0.5,2,3,-21,-17,WEST` means the first point scored 3, −21 and −17. The six examples illustrate inference only: nearest-center boundaries can disagree with the rectangular training regions, especially near their corners.

The last line reports elapsed milliseconds from `Stopwatch`. `session` covers the session constructor after runtime initialization, training and encoding. `first` includes first-call overhead, tensor creation, inference, output copying and disposal. `warm100Total` covers 100 more predictions of the first point after the six checks, including comparison with the first result. It is a total. These intervals exclude the launcher, compilation and process startup. One local observation was `ms session=15.195800 first=11.280300 warm100Total=1.526700`. Timings vary; tests check positive durations only. No performance target, hardware placement or cross-version compatibility follows from this run. The [Windows ML release table](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions) lists the pinned package under release history; this exercise does not qualify the current release.

### Why six correct predictions are insufficient

The `challenge` line reports a second disjoint set of 196 inputs, outside the timing loop. Each axis runs from 0.25 through 6.75 in steps of 0.5. Extend the original integer regions to continuous coordinates by putting the boundaries halfway between 3 and 4: north above 3.5; otherwise west below x=3.5 and east above. No challenge input lands on either boundary. PowerShell recomputes nearest-center predictions independently using scaled integer distances.

| Actual region | Predicted WEST | Predicted EAST | Predicted NORTH |
|---|---:|---:|---:|
| WEST | 48 | 0 | 1 |
| EAST | 0 | 48 | 1 |
| NORTH | 6 | 6 | 86 |

The runtime matched the independent distance calculation for the aggregate matrix, yet only 182/196 classifications matched the intended regions. The learned diagonal boundaries miss points near the rectangular borders. Passing the suite requires reproducing this limitation. It establishes no quality threshold for another task.

## Check synthetic orders with Add

Each semicolon-separated row is an independent `stockA,stockB,requestA,requestB` scenario. Supply 1–100 rows of decimal digits (0–1,000,000 per field, no spaces or signs). Use synthetic values only: command lines can appear in history. The app never changes inventory or sends orders.

The app validates the entire batch, then reuses one session to run `Add(stock, -request)` once per row. It checks both returned balances against integer subtraction. The bounds keep every difference exactly representable as FLOAT. A negative balance for either item yields `HOLD`; zero remaining stock is sufficient to `SHIP`. The decisions are application rules over graph outputs. The example above returns this CSV on stdout:

```csv
order,balanceA,balanceB,decision
1,5,0,SHIP
2,-3,1,HOLD
3,6,-1,HOLD
```

Only consume stdout as CSV on batch exit 0. Compiler diagnostics go to stderr. Invalid input, incorrect balances or an inference failure return 1 without a partial report. For example, `./examples/windows-ml-smoke/smoke.ps1 -RunLocal -Batch '7,3,2,3;1,2,3'` identifies order 2 and returns 1. The test script checks both shortage positions, exact stock, boundary counts, invalid rows and batch size, opt-in, missing DLLs and changed bytes.

## Classify synthetic swatches with MatMul

```powershell
pwsh -NoProfile -File examples/windows-ml-smoke/smoke.ps1 -RunLocal -Classify '804000;004080;408040;808080'
```

```csv
rgb,redScore,greenScore,blueScore,label
804000,0.75,0,-0.75,RED
004080,-0.75,0,0.75,BLUE
408040,-0.25,0.5,-0.25,GREEN
808080,0,0,0,RED
```

Use 1–100 semicolon-separated `RRGGBB` hex values, either case, without `#` or spaces. Choose one of `-Classify` and `-Batch`. Consume CSV only on exit 0. An invalid swatch returns 1 with its position and no partial report.

1. Decode each swatch in red, green, blue order. Divide the bytes by 256 to make an exactly representable FLOAT `[1,3]` row. For example, `804000` becomes `[0.5, 0.25, 0]`.
2. A separate in-memory ONNX `MatMul` graph multiplies the row by a `[3,3]` matrix with 2 on the diagonal and −1 elsewhere. Each score doubles one channel and subtracts the other two. Swapping red and blue in the first example reverses their scores.
3. Decode the highest score as the dominant channel. Ties favor the first channel in RGB order, so even gray `808080` yields `RED`. These are signed scores, not probabilities. The weights are hand-picked for this synthetic exercise; no model was trained.

The tests independently compute each score as `(3 × channel − sum of bytes) / 256` and derive labels directly from the raw bytes. They cover reversed channels, ties, black, white and malformed input.

## Local prerequisites and limits

Requires the installed .NET SDK 11.0.101 and runtime/reference pack 11.0.1 under `%ProgramFiles%\dotnet`, plus trusted local `Microsoft.Windows.AI.MachineLearning` 2.5.96 and `System.Numerics.Tensors` 9.0.0 under `%USERPROFILE%\.nuget\packages`. Missing prerequisites or different DLL hashes block execution (2); other failures are nonzero. The hashes pin the tested cache bytes, not publisher identity. Only use packages you have rights to test. No redistribution rights are implied; do not commit or distribute binaries.

The script verifies temporary copies, compiles directly with Roslyn, opts out of .NET CLI telemetry, disables ORT telemetry before session creation and removes its temporary directory. No restore, explicit downloads, application network requests or provider provisioning. [ORT initialization](https://github.com/microsoft/onnxruntime/blob/v1.28.3/onnxruntime/core/session/environment.cc#L389-L391) precedes telemetry disablement; [platform telemetry](https://github.com/microsoft/onnxruntime/blob/v1.28.3/docs/Privacy.md) and zero egress are unverified. [Windows ML 2.5.96 ships ORT 1.28.3](https://learn.microsoft.com/windows/ai/new-windows-ml/onnx-versions); this check cannot qualify a different release. CS1701 is expected here: the cached binding targets .NET 8 and the compiler uses .NET 11 references.

`Smoke.cs` authors both graphs in memory using [onnx.proto](https://github.com/onnx/onnx/blob/main/onnx/onnx.proto). `08 08` sets IR 8; `3A 46` opens the 70-byte Add graph. `0A 0E` starts its single node (`a`, `b` → `c`, `Add`); `5A` and `62` mark inputs and output, each typed FLOAT (1) with one dimension of size 2. `42 02 10 0D` imports default opset 13. The 85-byte MatMul graph takes the weights as a second input. Neither graph needs an external model.

With `-RunLocal` alone, exit 0 requires actual ORT results `[5,7]` and `[-3,0]` and rejection of a length-one `a`. All modes exercise the [runtime shipped with Windows ML](https://learn.microsoft.com/windows/ai/new-windows-ml/run-onnx-models) on synthetic graphs. Execution-provider qualification, selection, hardware placement, performance, trained-model quality and deployment readiness remain unverified.
