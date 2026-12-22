# 8. Plan a two-note Foundry Local batch

The goal is one model load, two independent summaries and no partial batch if the second request fails. Start with the [notes workflow](../../examples/foundry-local-notes/README.md), not a registration command.

**Checked — advisory plus four model-free negative cases using disposable fixtures:**

```powershell
./winai qualify -Target foundry
pwsh -NoProfile -NonInteractive -File examples/foundry-local-notes/tests/qualify-offline.ps1
```

1. Review the [isolation procedure](../foundry-build.md). With temporary test-write approval, run the negative suite. Exit 0 means it rejected the bad evidence; it does **not** clear manager startup.
2. For strict offline use, stop before startup or registration. With feed-read approval, the separate `examples/foundry-local-notes/qualify-offline.ps1` check distinguishes missing or invalid evidence (2) from a matching feed still blocked on isolation (3). Neither permits inference.
3. **Exercise:** trace [Workflow.cs](../../examples/foundry-local-notes/Workflow.cs) with the example's fake tests. Expect a fresh session per note, then cleanup before printing `garden:` and `orbit:`. A truncated second reply must suppress both drafts. Reject any proposal presented as a confirmed date.

**Example evidence:** locked build and standalone library loading were checked, not native inference. Only consider the separate manual batch procedure under an explicitly approved operating policy. Otherwise keep the fake or compare the [direct cached trial](04-llm.md), which also doesn't certify isolation.
