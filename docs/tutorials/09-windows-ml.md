# 9. Check a graph with the runtime shipped in Windows ML

Start with a tiny classifier whose outputs you can check by hand. The [Windows ML smoke project](../../examples/windows-ml-smoke/README.md) builds its own graphs in memory, not from a downloaded model.

**Checked — recommendation only:**

```powershell
./winai recommend -Goal onnx
```

1. Review the project's local prerequisites and [DLL pins](../../examples/ort-runtime.ps1). On a matching Windows x64 setup, obtain approval for temporary compilation and synthetic graph execution. Otherwise read [Trained.cs](../../examples/windows-ml-smoke/Trained.cs) and work through step 3 on paper.
2. **Exercise:** run `./examples/windows-ml-smoke/smoke.ps1 -RunLocal`. Require `[5,7]`, `[-3,0]` and rejection of the wrong input length. A blocked runtime is not a classifier failure.
3. With a separate grant, repeat with `-RunLocal -Train`. Compare the first point `(0.5, 2)` against scores `3, -21, -17` in WEST, EAST, NORTH order. The largest score is WEST. Require all six held-out points to pass and malformed widths to be rejected.

This checks the graph contract and arithmetic on the pinned runtime. It doesn't prove all boundary points classify correctly or that any accelerator ran. Next: [qualify execution separately](10-devices.md).
