# Compare two ONNX Runtime packages

**Experiment.** See [all examples](../README.md).

Run one image model on the CPU with the ONNX Runtime from Windows ML, then with the standalone package. Compare the scores and times. From the repository root:

```powershell
pwsh -NoProfile -File examples/windows-runtime-compare/test.ps1
```

This command only checks that nothing runs without your permission. A real run needs a model and cached packages. See the [requirements and recorded results](../../docs/windows-runtime-compare.md).
