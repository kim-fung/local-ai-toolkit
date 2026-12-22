# 12. Migrate one operation without losing the old provider

Suppose an app already uses Ollama for note summaries. Compare a cached alternative without changing the app's default or starting either provider.

**Checked — planning only:**

```powershell
./winai init -Goal chat -Provider Ollama
./winai recommend -Goal chat -Provider Ollama
./winai examples run qwen -Model Medium
```

1. Write down the existing contract: one synthetic note in, one complete sentence or an explicit failure out. Preserve cancellation, data boundaries and the old provider's selection. The name above is a user-supplied starting point, not evidence of a running service.
2. **Illustrative comparison:** take the same garden and orbit inputs and rubric from the [cached trial](04-llm.md). With separate approval for each route, run the baseline and candidate independently. Don't mirror live traffic. Compare required facts, unsupported commitments, cold and warm latency, peak memory and cancellation against pre-agreed limits.
3. Before any rollout, exercise an unavailable candidate using a double. Reject partial text and late replies. Restore the original selection explicitly and rerun the same fixture. If the old route isn't permitted by policy, fall back to manual editing, not an automatic network call.

Keep a row per route: `revision | facts | errors | latency | memory | rollback | verdict`. Missing evidence means hold. Keep the incumbent if it meets the need and the candidate doesn't offer a verified benefit. See [provider choices](../providers.md).
