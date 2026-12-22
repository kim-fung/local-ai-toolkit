# 5. Test an Electron image service without opening Electron

An editor user cancels one caption and starts another. Test which request owns the result before connecting a model. Use an existing approved Node runtime and review the [service harness](../../examples/electron-image-service/README.md) first.

**Checked — model-free; runs local tests and child processes:**

```powershell
node --test examples/electron-image-service/service.test.cjs examples/electron-image-service/caption.test.cjs
```

1. In [service.test.cjs](../../examples/electron-image-service/service.test.cjs), trace a synthetic window through the fake IPC registry. Identify where cancellation or window cleanup makes an old result unusable.
2. In [caption.test.cjs](../../examples/electron-image-service/caption.test.cjs), compare a successful child with startup failure and timeout. Run the command with test approval. Require zero failures and check recovery, not just the happy path.
3. For an editor integration, keep worker selection in the main process. Test a late first reply after a replacement request. Accept only the current job's reply; if the worker cannot start, leave manual caption editing available.

**Boundary:** the child is real, the model runtime is fake and the success text is a marker. Electron packaging, native execution and caption quality remain untested here. Next: [check caption content separately](06-captions.md).
