# 6. Check whether captions describe the right image

The [caption runner](../../examples/local-caption/README.md) draws a clock and a stop sign in memory. No photos or file picker are needed. Check the listed x64 SDK and cached runtime prerequisites first.

**Checked — model-free, with temporary files and local compilation:**

```powershell
pwsh -NoProfile -File examples/local-caption/test.ps1
```

1. With local test approval, run the command. Require a pass for consent, budget, size and digest guards and a successful process exit. These checks exercise preprocessing and decoding controls without generating captions.
2. **Exercise:** only if the exact reviewed assets are already staged and inference is approved, repeat with `-RunLocal`. Otherwise stop at the controls and retain manual descriptions.
3. Score both captions before showing either to a user. Require `clock` on the clock, and `stop sign`, `red` and `blue` on the sign. Reject a caption that names the opposite object. Inspect any extra details: a wall behind the clock is not established by the plain background.

Record required terms, cross-image errors and invented details separately. Two passing captions are a smoke test, not proof of general accuracy. [Worker tests](05-electron.md) address delivery and cancellation, not image content.
