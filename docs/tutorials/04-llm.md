# 4. Try a local language model without a service

Use the [cached Qwen trial](../../examples/cached-qwen/README.md) to separate exact copying from summarization. It takes fixed requests, not personal prompts.

**Checked — preview:**

```powershell
./winai models compatibility -Model Medium -Goal chat
./winai examples run qwen -Model Medium
```

1. Compare the required revision with the [cache pins](../../examples/cached-qwen/pins.psd1) under approved inspection. A role match doesn't mean the model exists. Stop on a missing file or different revision.
2. With approval for private temporary staging, compilation and local generation, repeat the second command with `-RunLocal`. Keep the three outputs separate and treat them as text, never instructions.
3. Score each row independently. Copy: only `MAPLE` after trimming. Garden: Mira, tulips, April, roses rejected, no confirmed delivery date. Orbit: Mina, postponed satellite test, June 8 proposed rather than confirmed. Fail a summary that borrows facts from the other note.

**Exercise:** a failed copy returns 1 even if summaries appear. Conversely, a correct copy doesn't certify either summary. Record three verdicts, not the drafts. If generation is unavailable, return a [source notice](02-search.md) instead of inventing an answer. For a managed lifecycle, compare [Foundry Local](08-foundry.md).
