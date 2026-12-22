# Local image organizer

Use PowerShell 7.5+ on Windows x64. Pick a **private, dedicated library directory** and a separate folder of trusted local PNG/JPEG images. Use fixed local drives outside the checkout, without links or cloud sync. The library stores absolute paths, SHA-256 IDs, human notes, tags and classifier guesses in plain text (`images.json`), not copies of the images. Protect the library and terminal history accordingly.

```powershell
$app = './examples/image-organizer/run.ps1'
$lib = "$env:LOCALAPPDATA\MyImageIndex"
$folder = 'C:\Drawings'
& $app Import -Library $lib -Folder $folder -ManualOnly
& $app Duplicates -Library $lib
& $app Search -Library $lib | Format-List

# Choose a full Id from Search. Duplicate paths share annotations.
$id = Read-Host 'Image Id'
& $app Edit -Library $lib -Id $id -Tags 'draft','studio' -Description 'First drawing for the workshop'
& $app Search -Library $lib -Query workshop
& $app Edit -Library $lib -Id $id -Tags 'final'   # replaces tags; @() clears them
```

## Add model guesses

```powershell
$pack = 'C:\Models\Vision'
& $app Import -Library $lib -Folder $folder -Directory $pack -RunLocal
& $app Search -Library $lib -Query clock | Format-List
```

Only `Import -RunLocal` classifies new or previously manual entries. It uses the [pretrained Vision pack](../pretrained/vision.md) and [cached CPU runtime](../ort-runtime.ps1) (SDK 11.0.101, .NET 11.0.1 and the pinned runtime DLLs). No restore, download, service or model fallback. Review the [manifest and terms](../pretrained/assets.json) before use. The worker verifies the model and labels before and after copying. Temporary RGB crops, model copies and build outputs under `%TEMP%\windows-local-ai` are removed on normal completion, errors and cooperative cancellation.

`MobileNet` lists five ImageNet guesses, **not captions or confirmed tags**. The decoder ignores EXIF orientation, flattens alpha over white and center-crops to 224×224. Even a blank image gets guesses. `Description` and `Tags` are yours alone. Search matches a literal case-insensitive substring in paths, guesses, tags or description. No query lists all records.

## Batch and removal

- Import 1–200 files per folder, nonrecursively, up to 20 MB and 24 megapixels each. Decode only trusted inputs; the pixel limit is checked after opening. Invalid files abort the batch. Reimport to add paths or update changed bytes. Exact byte matches share one record; re-encoded or visually similar files do not. Missing paths are not pruned. Changed bytes get their own record; annotations on the old content disappear if it loses its last path.
- In another PowerShell window run `./examples/image-organizer/run.ps1 Cancel -Library "$env:LOCALAPPDATA\MyImageIndex"` during import. Cancellation is checked between images and before index replacement, not inside a decode or model call. Wait for the original command to confirm cancellation. A late request may miss the commit. Only one operation at a time; after a forced shutdown verify no organizer is active before removing stale `images.lock` or `images.cancel` markers.
- `& $app Delete -Library $lib -Id $id -ConfirmDelete` forgets the entire record, including all duplicate paths and notes. **Original files are never deleted.** Reimport can rediscover them but cannot restore notes.

## Synthetic checks

```powershell
./examples/image-organizer/test.ps1
./examples/image-organizer/test.ps1 -RunLocal -Directory $pack
```

The default exercises local indexing, deduplication, edits, search, rollback, cancellation and confirmed deletion without a model. The separate live check compiles the worker, classifies synthetic PNG/JPEG inputs and requires a clock in the drawn clock’s top five. This is a regression check, not a general accuracy or installed-package claim.
