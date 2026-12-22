# 3. Keep document search current

An index that finds a revoked document is worse than a temporary search outage. Practice with the [fictional campus catalog](../../examples/document-search/README.md), never a user directory.

**Checked — preview:**

```powershell
./winai examples run documents -Model Lexical
```

1. Check the pinned x64 SDK, runtime and cached DLLs, even for Lexical. After approving temporary compilation and evaluation, repeat with `-RunLocal`. This uses a temporary store. Check the update, deletion, revocation and rollback checks before trying persistence.
2. **Optional persistence exercise:** with separate storage and inference approval, an unused store name and the staged FP32 pack, follow **Try a persistent store** in the linked example. Keep the same store across processes. Initialize, search probe 1, then update `Cedar-01`, delete `Pine-10` and revoke `Z-copy`.
3. Search again before rebuilding. Require a stale-index refusal. If it returns old hits, stop using that snapshot. Rebuild FP32 and expect 234 rows reused and two rebuilt for this sequence.
4. If testing the Compact switch, require AVX2 and the approved export. Expect all 236 rows rebuilt. Finish with the sample's rollback and probe 61. Check that switching back to lexical search did not restore deleted content.

**Exercise:** record the first refusal and first valid post-rebuild result. If storage isn't approved, keep the temporary Lexical path; it doesn't prove cross-process persistence.
