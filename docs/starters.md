# Create a local AI project

**Already have a model from Ollama, LM Studio or Foundry Local?** [Create an app for it](cli.md#create-an-app-for-a-model-you-have). It is ready to use that model.

Use a trusted checkout, PowerShell 7 and a short, private path on a fixed local drive. The destination's parent must exist. Use a new directory or an empty one, outside this checkout and away from synced folders, inherited build customizations and other writers. No administrator privileges, service, model or global installer are required for the default samples.

Generation stages files in a temporary `.lait-stage-…` folder **beside** your destination. The parent must permit that temporary write. In a restricted workspace, pick a new child of an approved private directory. Stop if you only have permission to write inside the destination itself.

## Try a .NET search query

Built-in keyword search looks for **all terms in the same notice**, in any order, ignoring case. Try keywords rather than a full question. For a console example, use the .NET SDK 9 or later. From the checkout:

`C:\work` must already exist. Replace it with a trusted, writable parent folder if needed. The preview describes the planned files; it does not guarantee that the destination can be created.

```powershell
$app = 'C:\work\SearchDesk'
if (!(Test-Path -LiteralPath (Split-Path $app) -PathType Container)) { throw 'Choose an existing parent folder.' }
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

`-Query` belongs to the generated .NET search project's `run.ps1`, not `./lait run`. In all three frameworks, search returns original notices in source order or reports no match. It never sends a query to a model, even with `LAIT_MODEL` set. The launcher's `--run-local` permits execution, not inference. Requesting inference with `./run.ps1 -RunLocal` for search exits 2; .NET also prints the labeled built-in result.

### Use a folder with spaces in its name

Put the path in a variable so PowerShell passes it as one value. Creation adds only the last folder, so the parent must already exist.

```powershell
$app = 'C:\work\Reading Room\Search Desk'
if (!(Test-Path -LiteralPath (Split-Path $app) -PathType Container)) { throw 'Choose an existing parent folder.' }
./lait new search --framework dotnet --destination $app
```

Expect `Dry run: create dotnet search source in C:\work\Reading Room\Search Desk` and no new folder. If the check stops with `Choose an existing parent folder.`, create the parent with `New-Item -ItemType Directory 'C:\work\Reading Room'` or choose another, then preview again. Add `--apply` after reviewing the preview.

### Change a notice and check your copy

Open **the generated** `$app\Program.cs`. In the `notes` array, change `Printing is on level two.` to `Printing is on level three.` and save. The app rebuilds itself when you run it after an edit.

```powershell
Push-Location -LiteralPath $app
try {
    ./run.ps1 -Query 'three'  # [B] Printing is on level three.
    ./run.ps1 -Query 'two'    # No match.
} finally { Pop-Location }
./lait validate --project $app  # Lists what you changed: Starter changed: Program.cs (exit 1)
```

Keep your edit. `validate` only compares files with the original, and `./lait build` and `./lait run` still work. `Desk.csproj` is an ordinary project, so you can open it in Visual Studio or [add the search adapter](integration.md). Before running the full tests, replace the `'two'` line in its `test.ps1` with `'three' = '[B] Printing is on level three.'`. Do not regenerate over the edited folder.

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

Read the generated README and scripts. The [WinUI template](../templates/winui/README.md) expects Windows x64, SDK 11.0.101, the matching .NET runtime and the eight reviewed NuGet archives listed in its `feed.csv`. A checkout with the [Office guide feed](../examples/winui-local-ai/README.md) already staged can use the following path. A new checkout has no such packages: [preview and fetch them](../examples/winui-local-ai/README.md#get-the-archives-from-nugetorg) first. Stop if prerequisites are missing.

```powershell
$feed = (Resolve-Path -LiteralPath './examples/winui-local-ai/.local/feed').Path
./lait build --project $app --feed $feed --apply
./lait run --project $app --run-local --smoke
./lait run --project $app --run-local
```

Ask when the library opens. The built-in rules should return the weekday hours and cite Notice 1. The smoke command opens and closes the native window automatically. It does not call an inference service. The interactive launch grants permission to start the sample with its built-in behavior. Live model requests are a separate choice described in the generated README.

## Work independently

Inside a new generated app, `./lait --help` lists `build`, `test` and `run`. `./lait --version` reports `lait starter 1.0.0-beta.6`. The long name `./local-ai-toolkit` is checkout-only. You can move the entire source folder and use `./lait test --apply` from inside it after reviewing the scripts and building the project. WinUI needs a separately staged feed for the build.

The checkout validator compares only the expected starter input files and selected capability. It rejects edits to those files; it does not audit extra files, inherited build targets, runtime binaries, models or third-party licenses.

Starting with `0.33.0-preview.2`, generation copies the checkout's [LICENSE](../LICENSE) and [NOTICE.md](../NOTICE.md) into every starter. Keep them with the generated source. Preserve the MIT copyright and permission notice when distributing copies or substantial portions, including in packaged apps. Check dependencies and models separately.

**Upgrading an older starter:** New projects record `format: lait-1` and `generatorVersion` in `lait-project.json`. Neither field proves origin. The checkout compares the expected files, including the single launcher `lait.ps1` and both notice files, byte for byte (the capability is checked separately). `Starter changed` lists differences that may be template changes or your edits.

`validate` stops on any difference, an older marker format or missing version details. `build` and `run` need only a valid marker, so your edits are fine. Nothing is migrated automatically. To compare, generate the same app in a new folder and carry your edits over. Do not just rename the old marker or copy in a new launcher.

## Generate a Foundry Local app

This one runs a real language model: summaries, chat and answers from your documents, each with a check to do before you trust it. You need the .NET 10 or 11 SDK. Building downloads about 270 MB of packages, and models are a separate, explicit step.

```powershell
$app = 'C:\work\Notes'
./lait new summarize --destination $app
./lait new summarize --destination $app --apply
./lait build --project $app --apply
./lait run --project $app --run-local --smoke
```

The smoke check needs no model. Then follow [the app's README](../templates/foundry/README.md) to see a model's size and license, download it and use it. To compare models on made-up notes or your own:

```powershell
./lait evaluate summarize --project $app --model MODEL --other MODEL
```

Add `--run-local` to run it.

## Other capabilities and frameworks

| Framework | Capabilities | Default check |
|---|---|---|
| `winui` | knowledge, search, chat, vision, ocr | App-local WinUI window with fictional library data and synthetic signs |
| [dotnet](../templates/dotnet/README.md) | chat, search, knowledge, vision | Console project with no packages |
| [server](../templates/server/README.md) | summarize | Checks without a model. Real answers need Ollama or LM Studio |
| [foundry](../templates/foundry/README.md) | summarize, chat, knowledge | Checks without a model. Real answers need a downloaded Foundry Local model |
| [electron](../templates/electron/README.md) | chat, search | Node checks with simulated responses; provide an approved Electron executable separately for a native window |

`./lait new` prompts for a task. Without `--destination` a new project defaults to `Lait-<task>` beside the checkout. Without `--framework` it defaults to WinUI, or to Foundry for `summarize`. `./lait add search --project 'C:\work\Reader' --framework dotnet` previews a companion project in `C:\work\Reader-lait-search`. Confirm with `--apply`. A sibling avoids adding generated C# to the existing project's recursive build inputs. Review the companion and integrate the provider at your app's existing service boundary; `add` does not edit the existing project or its dependencies.

Generation never replaces a nonempty destination. A new folder is staged then renamed. Existing empty folders preserve their permissions. If a collision interrupts a move into an empty folder, inspect the partial files and retry in a fresh location. The generator leaves transferred files intact to avoid deleting concurrent edits. Preserve any changes before removing an unwanted project.

## Add a coding agent separately

For an existing app with a supported root manifest, [review the in-project integration](integration.md). Use this only when you intend to add a search module to that app. The ordinary companion command above stays separate.

Back in the **full checkout**, preview `./lait agents install --host-name OpenCode --project $app`. Only after reviewing the destination add `--apply`. Then use `./lait agents verify --host-name OpenCode --project $app`. Confirm the active host path and use the [host-specific instructions](host-routes.md). The generated launcher does not manage host files. Try this first request:

> Trace the current answer path and its source. Add a no-answer test for a question the fictional notices cannot answer. Keep keyword search available without a model. Do not install packages or send data.
