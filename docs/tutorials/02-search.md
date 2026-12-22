# 2. Find a notice by meaning

Can an employee who asks about getting paid back find the expenses policy? Use the six fictional notices in the [MiniLM fixture](../../examples/pretrained/retrieval.md).

**Checked — advisory and preview; the path is illustrative:**

```powershell
./winai models compatibility -Model search -Goal search
./winai examples run search -Directory 'C:\fixtures\models'
```

1. Predict the keyword winner for “How do I get paid back for a work trip?” The simple overlap counter rewards `for` and `a` in the badge notice. Write down `expenses` as the correct answer before running.
2. Review the [x64 runtime and pack requirements](../../examples/pretrained/README.md). With file-read approval, substitute your approved FP32 directory in `./winai models verify search -Directory 'C:\fixtures\models'`. Stop if the graph or vocabulary fails verification.
3. Preview with that same directory. Only with compilation and inference approval, append `-RunLocal` to the preview command. Compare both winners for each question, not just the similarity scores.

**Exercise:** expect semantic `expenses` versus lexical `badge`, and 5/5 versus 4/5 overall. These five questions don't test when to return nothing. Without a pack, use the [keyword guide](01-winui.md). Before shipping, [test unsupported questions](14-quality.md).
