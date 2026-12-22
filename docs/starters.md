# Create a local AI project

Use a trusted checkout, PowerShell 7 and a short, private path on a fixed local drive. The destination's parent must exist. Use a new directory or an empty one, outside this checkout and away from synced folders, inherited build customizations and other writers. No administrator privileges, service, model or global installer are required for the default samples.

Generation stages files in a temporary `.winai-stage-…` folder **beside** your destination. The parent must permit that temporary write. In a restricted workspace, pick a new child of an approved private directory. Stop if you only have permission to write inside the destination itself.

## Try a .NET search query

Built-in keyword search looks for **all terms in the same notice**, in any order, ignoring case. Try keywords rather than a full question. For a console example, use an installed stable .NET SDK 9 or newer and its matching reference pack. From the checkout:

```powershell
$app = 'C:\work\SearchDesk'
./lait new search --framework dotnet --destination $app
# After approving the write:
./lait new search --framework dotnet --destination $app --apply
./lait validate --project $app
# Review the generated README and scripts before running. The first run builds locally.
Push-Location -LiteralPath $app
try {
    ./run.ps1 -Query 'LEVEL printing'  # [B] Printing is on level two.
    ./run.ps1 -Query 'blue printing'   # No match. The terms are in different notices.
} finally { Pop-Location }
```

`-Query` belongs to the generated .NET search project's `run.ps1`, not `./lait run`. In all three frameworks, search returns original notices in source order or reports no match. It never sends a query to a model, even with `WINAI_MODEL` set. The launcher's `--run-local` permits execution, not inference. Requesting inference with `./run.ps1 -RunLocal` for search exits 2; .NET also prints the labeled built-in result.

### Change a notice and check your copy

Open **the generated** `$app\Program.cs`. In the `notes` array, change `Printing is on level two.` to `Printing is on level three.` and save. The generated runner refuses to use an old DLL after an edit. Start in the toolkit checkout with the same `$app`; the next block switches to the generated app for the build and queries, then switches back for validation.

```powershell
Push-Location -LiteralPath $app
try {
    ./build.ps1  # In the generated application
    ./run.ps1 -Query 'three'  # [B] Printing is on level three.
    ./run.ps1 -Query 'two'    # No match.
} finally { Pop-Location }
./lait validate --project $app  # Expected: Starter changed: Program.cs (exit 1)
```

Keep your edit. Checkout validation checks for an unchanged starter, not a working customization. Use the generated project's reviewed scripts from now on. Update the `two` test case in its `test.ps1` to expect the new wording for `three` before running the full tests. Do not regenerate over the edited folder.

## Generate Electron search

```powershell
$app = 'C:\work\ElectronDemo'
./lait new search --framework electron --destination $app
# Only after reviewing the preview and approving the write:
./lait new search --framework electron --destination $app --apply
./lait validate --project $app
```

Creation and validation do not launch Electron. Repeating creation against the populated folder is refused. For intentional edits use the generated project's own reviewed build and test scripts. Keep your changes if checkout validation reports a difference.

## Generate a WinUI 3 library desk

Run the following from the checkout root. Replace the paths first. The first command previews; the second writes source without restoring packages.

```powershell
$app = 'C:\work\LibraryDesk'
./lait new knowledge --framework winui --destination $app
./lait new knowledge --framework winui --destination $app --apply
./lait validate --project $app
```

Read the generated README and scripts. The [WinUI template](../templates/winui/README.md) expects Windows x64, SDK 11.0.101, the matching .NET runtime and the eight reviewed NuGet archives listed in its `feed.csv`. A checkout with the [Office guide feed](../examples/winui-local-ai/README.md) already staged can use the following path. A new checkout has no such packages. Stop if prerequisites are missing.

```powershell
$feed = (Resolve-Path -LiteralPath './examples/winui-local-ai/.local/feed').Path
./lait build --project $app --feed $feed --apply
./lait run --project $app --run-local --smoke
./lait run --project $app --run-local
```

Ask when the library opens. The built-in rules should return the weekday hours and cite Notice 1. The smoke command opens and closes the native window automatically. It does not call an inference service. The interactive launch grants permission to start the sample with its built-in behavior. Live model requests are a separate choice described in the generated README.

## Work independently

Inside a new generated app, `./lait --help` lists `build`, `test` and `run`. `./winai` remains available for older commands. Both launchers report `lait starter 1.0.0-beta.1` with `--version`. The long name `./local-ai-toolkit` is checkout-only. You can move the entire source folder and use `./lait test --apply` from inside it after reviewing the scripts and building the project. WinUI needs a separately staged feed for the build.

The checkout validator compares only the expected starter input files and selected capability. It rejects edits to those files; it does not audit extra files, inherited build targets, runtime binaries, models or third-party licenses.

Starting with `0.33.0-preview.2`, generation copies the checkout's [LICENSE](../LICENSE) and [NOTICE.md](../NOTICE.md) into every starter. Keep them with the generated source. Preserve the MIT copyright and permission notice when distributing copies or substantial portions, including in packaged apps. Check dependencies and models separately.

**Upgrading an older starter:** New projects still record `generatorVersion` in `winai-project.json`. That field is not proof of origin. The checkout compares the expected files, including `lait.ps1`, `winai.ps1` and both notice files, byte for byte (the capability is checked separately). `Starter launcher drift` identifies the pre-rename `winai.ps1` even though the version is unchanged. `Starter version drift` identifies a known older release, even if the marker predates version tracking. Other listed differences may be template changes or your edits. `Starter changed` means the files differ without a recognized older launcher; it does not establish who changed them.

Checkout validation, approved builds and approved runs stop on mismatches, including missing or inconsistent version metadata. Nothing is migrated automatically. Keep the original folder. Generate the same framework and capability in a new folder, compare the files and carry your edits over deliberately. Alternatively, after reviewing the original project's scripts, use its own launcher from that folder:

```powershell
Set-Location -LiteralPath $app
./winai --help
./winai test --apply
./winai run --run-local
```

## Other capabilities and frameworks

| Framework | Capabilities | Default check |
|---|---|---|
| `winui` | knowledge, search, chat, vision, ocr | App-local WinUI window with fictional library data and synthetic signs |
| [dotnet](../templates/dotnet/README.md) | chat, search, knowledge, vision | Console, installed .NET compiler, no package restore |
| [electron](../templates/electron/README.md) | chat, search | Node checks with simulated responses; provide an approved Electron executable separately for a native window |

`./lait new` prompts for a task. Without `--destination` a new project defaults to `WinAI-<task>` beside the checkout. Without `--framework` it defaults to WinUI. `./lait add search --project 'C:\work\Reader' --framework dotnet` previews a companion project in `C:\work\Reader-winai-search`. Confirm with `--apply`. A sibling avoids adding generated C# to the existing project's recursive build inputs. Review the companion and integrate the provider at your app's existing service boundary; `add` does not edit the existing project or its dependencies.

Generation never replaces a nonempty destination. A new folder is staged then renamed. Existing empty folders preserve their permissions. If a collision interrupts a move into an empty folder, inspect the partial files and retry in a fresh location. The generator leaves transferred files intact to avoid deleting concurrent edits. Preserve any changes before removing an unwanted project.

## Add a coding agent separately

For an existing app with a supported root manifest, [review the in-project integration](integration.md). Use this only when you intend to add a search module to that app. The ordinary companion command above stays separate.

Back in the **full checkout**, preview `./lait agents install --host-name OpenCode --project $app`. Only after reviewing the destination add `--apply`. Then use `./lait agents verify --host-name OpenCode --project $app`. Confirm the active host path and use the [host-specific instructions](host-routes.md). The generated launcher does not manage host files. Try this first request:

> Trace the current answer path and its source. Add a no-answer test for a question the fictional notices cannot answer. Keep keyword search available without a model. Do not install packages or send data.
