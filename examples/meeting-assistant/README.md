# Meeting notes · native WinUI 3

**Featured example.** See [all examples](../README.md).

Try a synthetic meeting without recording anyone. The editor needs no model. Only the separate, explicitly requested transcription step uses AI. No downloads, service, cloud fallback, deployment or telemetry code in the example.

## Run from this directory

Use Windows x64 with an interactive desktop, PowerShell 7, .NET x64 SDK 11.0.101 and the [approved WinUI feed](../winui-local-ai/README.md) already present in `../winui-local-ai/.local/feed`. The build verifies the eight archives against the sibling manifest and signatures (offline revocation mode), then restores locked packages to this example's own `.local`. If the feed is missing or verification fails, stop; don't substitute a public feed. Keep the checkout, cache and output private, trusted and free of links.

```powershell
pwsh -NoProfile -File ./build.ps1
pwsh -NoProfile -File ./test.ps1
./bin/Release/net11.0-windows10.0.26100.0/Meeting.exe
```

Keep the build in place. From the checkout root you can also launch it with `./lait examples run meeting --run-local`. Edit `sample.txt` in memory, or put a synthetic UTF-8 file in `.local`, enter its filename and choose **Import**. Use 1–64 ASCII letters, digits, `_` or `-` plus `.txt`, up to 32,000 bytes. One `[hh:mm:ss] text` per line in ascending order; repeated timestamps are OK. Find next wraps; try searching for Friday, changing it to Thursday and checking Actions.

Importing or closing with unsaved edits asks you to **Cancel** (keep editing), **Export** (save before continuing), or **Discard**. Failed exports stop the operation. Failed imports leave the current text intact. Export writes a new `.local/notes-*.md` including the transcript; it never changes the source file. No autosave. Remove exports when finished.

The draft quotes the first two sentences, then matches English questions/pending items, decisions and actions in that priority order. It doesn't resolve negation, infer owners or deduplicate. Speaker names are just text. Check the source before relying on anything.

## Optional local speech test

Requires `System.Speech` in PowerShell, an installed offline US English desktop voice and a CPU compatible with the pinned Windows x64 executable. Only use approved, independently reviewed assets. No installer or fetcher is provided. With separate authorization, stage these exact files over verified HTTPS. The adapter rejects incorrect sizes and SHA-256 hashes **before** extracting just the CLI and four DLLs.

| Private file | Immutable source and terms | Bytes | SHA-256 |
|---|---|---:|---|
| `.local/whisper.zip` | [whisper.cpp v1.8.2 whisper-bin-x64.zip, GitHub asset 304492409](https://api.github.com/repos/ggml-org/whisper.cpp/releases/assets/304492409) (`Accept: application/octet-stream`), [MIT](https://github.com/ggml-org/whisper.cpp/blob/4979e04f5dcaccb36057e059bbaed8a2f5288315/LICENSE) | 3832432 | `b1514ebc099765e39fa37eb780b92a140a94c86bb0b3b3d98226b38825979732` |
| `.local/tiny.bin` | [ggml-tiny.en.bin](https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-tiny.en.bin), [MIT model card](https://huggingface.co/ggerganov/whisper.cpp/blob/5359861c739e955e79d9a303bcbc70fb988958b1/README.md) | 77704715 | `921e4cf8686fdd993dcd081a5da5b6c365bfde1162e72b08d75ac75289920b1f` |

```powershell
pwsh -NoProfile -File ./test.ps1 -Actual
# Or generate one transcript and enter the filename in the app:
pwsh -NoProfile -File ./speech.ps1 -TranscribeSynthetic
```

This synthesizes a fixed library meeting as a 16 kHz mono 16-bit WAV, invokes whisper-cli on CPU with a 45-second deadline and removes the temporary audio and runtime directory. On success the script returns the full path of a new `.local/speech-<guid>.txt` without replacing existing files. Enter only the filename for import. No external audio paths accepted. Segment starts are truncated to seconds, not word timings. Voice and recognition differences can fail the smoke assertions. Use `sample.txt` if unavailable.

### Measure speech without opening the app

From this directory, with the same approved assets, voice and PowerShell but **no WinUI build required**:

```powershell
pwsh -NoProfile -File ./test.ps1 -SpeechOnly
# Or inspect the five reference/transcript pairs without scoring:
./speech.ps1 -EvaluateSynthetic | Format-List
```

The test runs two ordinary library transcriptions and five separate synthetic WAVs: library, negation, names, counts and a corrected meeting day. It uses a temporary private copy of the assets under `.local` (allow about 100 MB free). It rejects extra paths, conflicting modes, a wrong runtime digest, a short model and a missing model, then verifies recovery and preservation of the previous transcript. It removes its temporary copy and test results in `finally`. `-EvaluateSynthetic` returns objects, not transcript files. Only the ordinary `-TranscribeSynthetic` mode intentionally retains a new text file per call; remove it when done. An interrupted process or cleanup error can leave temporary files. Inspect `.local` before sharing anything.

The scorer removes segment timestamps, joins segments with spaces, lowercases invariantly and splits on runs outside ASCII `a-z` and `0-9`, dropping empty tokens. Punctuation (including apostrophes and hyphens) separates words. No number conversion, spelling aliases or filler removal. Word error rate (WER) is the minimum number of word insertions, deletions and substitutions divided by reference words. Corpus WER sums edits and reference counts before division. It can exceed 100%. Empty normalized text fails rather than silently scoring a missing result. The test checks the scoring arithmetic and reports WER, not a quality pass. Review the actual words: digits can inflate WER while one wrong name can matter more than the average suggests.

## Evidence and limits

`test.ps1` runs the native window with synthetic inputs, checks import, search, editing, unsaved choices, native close cancellation, failed export and import recovery, Markdown content, narrow layout and speech opt-in guards. `-Actual` generates two transcripts, checks the first is unchanged and imports the second by its returned filename to check the action and question. App-only XAML renders appear beside Meeting.exe: `meeting.png`, `unsaved.png`, `invalid.png`, `narrow.png`, and `speech.png` with `-Actual`. No desktop capture. These tests call control handlers in process, not physical input. Keyboard traversal, touch, screen reader and human acceptance remain unverified.

Existing WinUI feed reused without transfer. No binaries or screenshots committed.
