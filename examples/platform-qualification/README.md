# Platform qualification

**Experiment.** See [all examples](../README.md).

List which evidence is still missing before you can say an app supports a type of PC. Needs PowerShell 7.4 or later. From the repository root:

```powershell
pwsh -NoProfile -File examples/platform-qualification/test-device.ps1
```

This uses made-up device data and does not inspect your PC. Every target stays on hold. Exit 0 means the checker worked, not that a device passed. See the [full guide and recorded results](../../docs/platform-32.md).
