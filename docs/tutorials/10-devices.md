# 10. Compare CPU, GPU and NPU without guessing placement

Use one operation and the same synthetic inputs across three targets. For example, take the [region classifier](09-windows-ml.md) as a correctness reference, not as a device selector.

**Checked — these commands print plans, not hardware inventory:**

```powershell
./winai qualify -Target cpu
./winai qualify -Target gpu
./winai qualify -Target npu
```

1. Set expected labels, numeric tolerance, cold and warm latency budgets and whether CPU fallback is allowed **before** measuring. Start each row as unverified.
2. **Exercise:** on approved installed builds, follow the [target matrix](../target-qualification.md) with separate permission for inspection, execution and profiling. Record the actual process architecture, graph revision, runtime and driver class. Run first launch, warm repeat and restart.

| Requested route | Evidence to keep | Stop condition |
| --- | --- | --- |
| CPU | Reference scores and labels, malformed-input refusal | Mismatch or unsupported graph |
| GPU | Same outputs within tolerance, executed GPU partitions and CPU transfers | Only discovery evidence or silent fallback |
| NPU | Vendor, precision, production shapes and executed partitions | CPU compute under an NPU-only policy |

3. Test a missing provider using a prepared negative target or labeled double, not by removing a driver. Record a visible refusal or explicitly allowed fallback. Mark mixed execution as mixed, never NPU-only.

If profiling isn't authorized, leave placement unverified even when latency improves. A separately qualified CPU route can remain the default.
