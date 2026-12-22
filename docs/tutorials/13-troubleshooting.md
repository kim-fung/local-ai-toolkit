# 13. Diagnose a search run that cannot find its assets

Start with a preview that looks successful but has never loaded a model. The sample path is illustrative. Don't create it to satisfy the command.

**Checked — no asset inspection:**

```powershell
./winai examples run search -Directory 'C:\fixtures\models'
./winai diagnose -Issue assets
./winai models compatibility -Model compact -Goal search
./winai report
```

1. Read the preview's requested runner. Compact is a retrieval model, but this runner expects FP32. Compare the filenames and vocabulary in the [asset manifest](../../examples/pretrained/assets.json). A compatible role doesn't make two exports interchangeable.
2. **Exercise:** with read permission for an existing trusted pack, substitute its directory in `./winai models verify search -Directory 'C:\fixtures\models'`. Missing graph? Confirm the pack and path. Digest mismatch? Stop and ask the asset owner for the reviewed revision. Never rename a Compact graph or edit a pin to force a pass.
3. If verification passes but execution is blocked, compare the [runtime prerequisites](../../examples/pretrained/README.md) next. If only Compact is approved, preview `./winai examples run documents -Model Compact` instead; it uses its own staging location and requires AVX2.
4. Retry [the five-question check](02-search.md) only after resolving the first blocker and obtaining execution approval. A wrong winner after a successful run is a [quality issue](14-quality.md), not a missing file.

`report` prints instructions. Write a redacted finding such as “FP32 requested; Compact only; inference not run; awaiting approved FP32 pack.” Omit paths and raw logs. See [more failure modes](../troubleshooting.md).
