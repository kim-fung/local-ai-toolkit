# Offline package notice inventory

Use the [inventory script](../../tools/notice-inventory.ps1) to prepare a review queue, not a release decision. **Publication remains blocked.** From the repository root with PowerShell 7.4 or later:

```powershell
pwsh -NoProfile -File tools/notice-inventory.ps1
pwsh -NoProfile -File tools/notice-inventory.ps1 -Json
```

Exit zero means the inventory was produced. Neither format grants clearance. Missing inputs, malformed records, duplicate keys, unexpected target sizes or changes to the pinned feed stop the run. The script reads selected repository metadata only. It does not restore packages, search profiles or caches, open archives, visit terms links or verify installed files.

## Read the results

The [version-specific license register](../package-licenses.md) records a separate review of public publisher listings. The offline counts below deliberately measure evidence present in locks and feed metadata alone. `missing` means those inputs contain no pointer, even when the registry supplies one.

The twelve locks contain **16 direct and 116 transitive occurrences** across 22 targets. Explorer and its worker each have one lock for .NET 10 and one for .NET 11. A package repeated under a runtime target counts again. In JSON, `targets` includes empty graphs; `packages` groups case-insensitive package IDs by exact `resolved` version. Each `uses` entry identifies the project, lock path, target and dependency type. Requested ranges are not resolved versions.

| Local evidence | What to compare |
|---|---|
| [Desktop OCR](../../examples/desktop-ocr/packages.lock.json) and [.NET pipeline](../../examples/dotnet-local-pipeline/packages.lock.json) | Empty lock targets do not establish that an application has no other dependencies. |
| Foundry [managed](../../examples/foundry-local-notes/managed.lock.json) and [native-inclusive](../../examples/foundry-local-notes/packages.lock.json), and the [Explorer worker](../../examples/local-ai-explorer/Workers/Foundry/packages.lock.json) | Review `Microsoft.Extensions.AI.Abstractions` 9.5.0 and 9.8.0 separately, even though the first two graphs belong to one project. |
| [Image studio](../../examples/image-studio/packages.lock.json), [knowledge assistant](../../examples/knowledge-assistant/packages.lock.json), [explorer](../../examples/local-ai-explorer/packages.lock.json), [meeting assistant](../../examples/meeting-assistant/packages.lock.json) and [WinUI](../../examples/winui-local-ai/packages.lock.json) | Compare framework and `win-x64` occurrences with files actually deployed. |
| [WinUI feed](../../examples/winui-local-ai/feed.csv) | Seven archive names match locked IDs and versions. `Microsoft.Windows.SDK.NET.Ref` 10.0.26100.87 appears only in the feed, with no inferred direct or transitive use. |

Of **33 package/version pairs**, 25 have `missing` license evidence in these inputs and eight have a `pointer-only` filename or URL. `feedEvidence` records the archive name, recorded SHA-256 and terms reference. A match does not prove that another project used those bytes. Neither a pointer nor a digest supplies the license or third-party notices.

For every pair, follow the [dependency and notice review](../dependency-notices.md): reconcile the exact artifact and destination, distinguish build-only from bundled files, obtain applicable texts and exceptions, and record required credits, installed paths, reviewer and date. GitHub private reporting is enabled; end-to-end verification remains pending. [SECURITY.md](../../SECURITY.md) describes the current limits. Keep sensitive information private.

## What the parser checks

The inventory accepts the selected version-1 locks and expected target sizes, not every valid NuGet lock. In the forms below, `V` and `W` stand for three or four dot-separated groups of digits. Spaces after commas are literal.

- Each package requires `type`, a numeric version string in `resolved` and a `contentHash` shaped as 86 Base64 characters followed by `==`.
- `Direct` also requires a `requested` string of the form `[V, )` or `[V, V]` (identical endpoints). `Transitive` must omit `requested`.
- Either type may include a `dependencies` object mapping package IDs to strings of the form `V` or `[V, W)`. No other package fields are accepted. IDs use ASCII letters and digits separated by single dots, hyphens or underscores. IDs must be unique ignoring case within each target or dependency map.

These are syntax checks. They do not compare version bounds, check that `resolved` satisfies a request, follow edges to other records, recompute package hashes or authenticate lock contents. This is not a complete dependency graph or a replacement for the [distribution check](../distribution.md). It excludes other projects, templates, models and separately acquired assets.

Review scope, target counts and the normalized feed fingerprint in the script when pins change, then run the [mutation tests](../../tools/test-notice-inventory.ps1) with `pwsh -NoProfile -File tools/test-notice-inventory.ps1`.
