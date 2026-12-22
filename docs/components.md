# Reuse the local pipeline

Run `pwsh -NoProfile -File src/test.ps1` from the repository root with a local .NET 11 SDK. The script builds the library, two console apps and a check runner separately in Release mode. Restore sources are cleared. No downloads, service, credentials or private documents are required. Build output stays under `src/`.

Both apps reference [LocalPipeline.csproj](../src/LocalPipeline/LocalPipeline.csproj) directly. To reuse it, add a project reference to that file, keeping [Directory.Build.props](../src/Directory.Build.props) and [NuGet.Config](../src/NuGet.Config) alongside its parent directory as laid out in `src/`. No framework integration or package reference is needed.

- [Rank](../src/Rank/Program.cs) searches synthetic notices for `Lake fee`. Expect `managed-lexical: A,C,B`: both terms, subject alone, then field alone.
- [Verify](../src/Verify/Program.cs) retrieves a citation for `Lake access`. It prints `Abstain` for `Allowed`, then `A: Not allowed` for the exact supported answer. A retrieved ID alone does not establish support.
- [Checks](../src/Checks/Program.cs) exercises the same public API with scripted sessions, including explicit fallback, corrupt bytes, late output, a blocked stream and conflicting evidence. The script also compares both apps' complete output to their expected lines.

## Replace a provider

1. Supply a trusted `ModelId` (name, revision and uppercase SHA-256) independently of the artifact being checked. Create a [Route](../src/LocalPipeline/Pipeline.cs) with a runtime label, known local destination, qualified language, matching identity, artifact bytes and a factory. Unknown or remote routes are not eligible. This is caller-provided policy, **not** runtime discovery or a sandbox.
2. Open a fresh `ISession` from the verified byte snapshot. Do not reopen a file by name. The pipeline owns disposal, including on exceptions, and disposes the first session before opening a backup. The factory owns cleanup if construction fails. This copy-in-memory design is for small artifacts.
3. Deliver ordered deltas serially, propagate callback errors, honor the token and join all work before returning. Buffer drafts until `Complete`. A blank success becomes `Incomplete`. Caller cancellation throws `OperationCanceledException`; expiry throws `TimeoutException`. One cooperative deadline covers both attempts. It cannot forcibly interrupt blocking native code or cleanup.
4. Pass `fallback:` only for an explicitly approved alternative. Only `UnavailableBeforeEffects` with **no** publication permits one retry. Even an empty delta commits the attempt. Never report that status after a possible side effect. Exceptions are not retry signals. `Result` identifies the selected route and requested model; check status before claiming execution or success.

## What this proves

[NoticeSearch](../src/LocalPipeline/Notices.cs) is a portable managed lexical scorer. Its two pinned bytes weight subject and field term matches 3:1. It streams matching IDs in descending score order with ordinal ID tie-breaking. It is not a neural model, embedding index or hardware benchmark.

`Evidence.Supports` expects canonical structured strings, not prose. Supply the **full current snapshot** used for retrieval, not just top hits. It requires exact subject, field, value and citation, rejects blank fields and duplicate IDs, and abstains on contradictory values for that subject and field. It does not authenticate sources or infer synonyms. Keep the snapshot stable for the request and validate source provenance separately.
