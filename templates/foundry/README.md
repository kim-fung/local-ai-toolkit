# Summaries, chat and document answers with Foundry Local

A .NET console app that runs a language model on this PC. All the model code is in `LocalFoundry.cs`, which you can copy into another app.

You need Windows and the .NET 11 SDK. The first build downloads about 270 MB of packages. No model is included, and none is downloaded unless you say `--yes`.

## Build it and try the sample

```powershell
./lait build --apply
./lait run --run-local       # built-in example, no model
./lait test --apply
```

To build without the internet, pass a folder of packages with `--feed PATH`.

## Pick a model

```powershell
./run.ps1 models                                             # models this app already has
./run.ps1 info qwen3.5-2b-text-generic-cpu:1                 # size and license
./run.ps1 download qwen3.5-2b-text-generic-cpu:1             # shows them again, downloads nothing
./run.ps1 download qwen3.5-2b-text-generic-cpu:1 --yes       # downloads it
```

If you already have models from the Foundry Local command line, add `--cache "$env:USERPROFILE\.foundry\cache\models"` to each command.

## Use it

```powershell
$model = 'qwen3.5-2b-text-generic-cpu:1'
./run.ps1 summarize sample.txt --model $model
./run.ps1 ask 'When does the gate open?' --folder . --model $model
./run.ps1 chat --model $model
```

- **Summaries:** long text is split into parts of up to 600 characters, with one summary for each. If any part fails you get no summary, so nothing goes missing quietly. The app also lists sentences with words like "not", "if" and "unless", because small models sometimes reverse them.
- **Document answers:** the app finds up to four matching passages in the `.txt` and `.md` files directly inside the folder, by keyword. It shows the passage the model cited. If nothing matches or no passage is cited, it says so.
- **Chat:** it remembers up to eight turns while it is open and saves nothing.

Ctrl+C cancels. Exit codes: 0 finished, 2 wrong options or file, 3 model unknown or not downloaded, 4 failed or cut off, 130 cancelled.

## Before you rely on it

- Small models make mistakes. Compare every summary and answer with the original.
- A cited passage shows where to look. It does not prove the answer is right.
- With a downloaded model the app works offline, but it still tries to reach Microsoft for the model catalog.
- Anyone who can run the app can ask about every file in the folder you give it.

To compare models on your own notes, run this from the toolkit checkout:

```powershell
./lait evaluate summarize --project PATH --model MODEL --other MODEL --notes FOLDER --run-local
```

## What was tested

23 December 2026, one Windows x64 virtual machine, CPU only, `qwen3.5-2b-text-generic-cpu:1`. An AI assistant wrote the inputs and judged the results.

- **Document answers:** six questions about two short files. All three answerable ones were right with the right source, and the other three were declined.
- **Chat:** it remembered a name until `/clear`.
- **Long summaries:** a 6,251-character note took about a minute. All 12 names, dates and gate numbers were right, but about four of the 12 summaries said old hinges were not reused when the note only says nobody knew if they could be.
- **Why parts are small:** with 1,500-character parts the same model turned "Do not water the ferns this week" into "Water the ferns this week". With 600-character parts it got that right, but in a separate dense note it still left out that a fence would be replaced only if the council paid half.

No GPU or NPU was tested.

## Arm64

`./build.ps1 -Architecture arm64` builds for Windows on Arm. That build has never been run on an Arm PC.