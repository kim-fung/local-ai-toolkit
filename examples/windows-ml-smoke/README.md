# Offline Windows ML: check synthetic orders and classify RGB swatches

Developer-only, independent local testing. From the repo root in x64 PowerShell 7 on Windows:

```powershell
./examples/windows-ml-smoke/smoke.ps1            # BLOCKED, exit 2
./examples/windows-ml-smoke/smoke.ps1 -RunLocal  # original Add smoke test
pwsh -NoProfile -File examples/windows-ml-smoke/smoke.ps1 -RunLocal -Batch '7,3,2,3;1,2,4,1;9,1,3,2'
pwsh -NoProfile -File examples/windows-ml-smoke/test.ps1 -RunLocal  # all modes and failure cases
```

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
