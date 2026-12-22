# Local AI on Windows: synthetic knowledge console

## Criteria fixed before inference

Use pinned FP32 MiniLM for cosine retrieval over authorized synthetic notices and cached Qwen (Medium by default) for extractive answers. Use the highest scoring current sentence, minimum cosine 0.45, with an exact subject and attribute match. No fallback to an expected answer. Require a complete Qwen response matching the whole sentence exactly after surrounding whitespace removal. Only the host adds a citation (document, revision, zero-based half-open character range). A positive abstention is a failed check.

| Fixed question | Required answer | Citation |
|---|---|---|
| Where is the garden workshop? | The garden workshop is in Maple Hall. | garden@1:0-37 |
| Where is the music workshop? | The music workshop is in Cedar Hall. | music@1:0-36 |
| When does it start? (following the garden question) | The garden workshop starts at noon. | garden@1:38-73 |

The default run requires both location answers. Garden admission price (unsupported), archive workshop location (denied), and music location after revocation must abstain without generation or citations. Discard a completed result if its revision changes or permission is lost before publication. Reject invented text, extra claims and forged citations. Require recovery on a fresh supported request.

The optional synthetic conversation must resolve the follow-up from a validated garden turn, stream provisional output, discard a request cancelled after its first token, and recover on a new independent music question. A follow-up without valid history must abstain. No cancelled, stale or failed request may supply history or a final answer. Apply the same checks to any selected variant; report misses separately.
