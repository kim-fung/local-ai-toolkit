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

## Decide what to show when a suggestion fails

Keep the saved description separate from the suggestion preview. Clear the preview immediately on a new request, cancellation, account change or loss of access. Give each request its own ID, even when the same photo is selected twice. Check the account, permission, photo ID and revision before dispatch and again before showing anything.

For example, a shared photo desk could use this policy:

| Current request outcome | Preview |
|---|---|
| Complete, nonblank caption | Show the suggestion for review. Never auto-save it. |
| Provider explicitly unavailable | Show the latest authorized manual caption, labelled as manual, if nonblank. |
| Denied, cancelled, incomplete, malformed or unexpected error | Leave blank. Do not retry or switch providers. |
| Stale request or changed access | Discard the result without touching a newer preview. |

Test the distinction between an unavailable provider and a refusal. Start a request, edit the manual description and then return “unavailable”. Expect the edit, not the old description. Repeat with a refusal and expect a blank preview. Finally, start a second request and complete it before the first. The first result must not replace or erase the second, even if the provider ignores cancellation.
