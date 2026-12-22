# Local AI Image Studio

Review a local batch in a native WinUI 3 window. Model suggestions are optional. Nothing in the classifier or caption worker can approve a description.

## Run from the repository root

```powershell
pwsh -NoProfile -File examples/image-studio/build.ps1
pwsh -NoProfile -File examples/image-studio/test.ps1
pwsh -NoProfile -File examples/image-studio/test.ps1 -RunLocal
& ./examples/image-studio/bin/Release/net11.0-windows10.0.26100.0/Studio.exe
```

Keep the output tree and checkout together. Requires a trusted Windows x64 checkout, the [eight approved local archives](../winui-local-ai/feed.csv) already in `examples/winui-local-ai/.local/feed`, .NET SDK 11.0.101, .NET 11.0.1, standard PowerShell 7.5+ and an existing private `%TEMP%\windows-local-ai` directory on fixed local storage. The build checks archive sizes, hashes and signatures with offline revocation, then uses locked restore with a project-local cache and only that feed. No deployment, registration or model acquisition. See the [WinUI prerequisites and limitations](../winui-local-ai/README.md).

Only the opt-in model paths need the [pinned CPU runtime](../ort-runtime.ps1). Classification needs the [Vision pair](../pretrained/assets.json) in `%TEMP%\windows-local-ai\models`; captioning needs the [ViT-GPT2 assets](../local-caption/assets.ps1) in `examples/local-caption/.assets`. Review terms before running. The [organizer](../image-organizer/README.md) checks assets and copies and processes center crops. A guess can be wrong even on a simple drawing. This unpackaged target does not establish [package identity for Windows OCR](../desktop-ocr/README.md); enter relevant lettering manually. It makes no recognizer or language installation attempt.

## Review a batch

1. Paste an absolute local folder path without quotes. Use trusted, nonsynced folders outside the checkout, without links or concurrent writers. Import reads 1–200 PNG/JPEG files, nonrecursively, up to 20 MB and 24 MP each. Invalid input fails the batch. Classification is off unless checked before import.
2. Search names, tags, descriptions or guesses by literal substring. Exact byte duplicates share edits. Select an image for a full-frame preview (up to 900 pixels, no EXIF rotation). Check the original for fine detail. **Suggest caption** processes just the selected image. Neither guesses nor captions populate your fields.
3. Enter comma-separated tags and write your own alt text. Mark it reviewed for all copies. Editing either field clears approval. Export includes **all** reviewed files, not just search results. Choose an existing output folder; `alt-text.json` is never overwritten. The app rechecks the original bytes and writes a JSON array with `file` (basename), `sha256`, `alt` and `tags`. Protect this plain-text file.
4. Export before closing. One batch per window; notes live in memory. The temporary index contains absolute paths and model guesses; previews are local PNGs. Normal exit removes the session directory. Cancel is cooperative between steps; a running model call can take time and a committed export may finish first. Closing during work requests cancellation; close again after it stops. A forced termination can leave `studio-<guid>`, `organizer-<guid>` or `caption-<guid>` under `%TEMP%\windows-local-ai`.
